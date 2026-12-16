import { createServer as createHttpServer } from 'node:http';
import { pathToFileURL } from 'node:url';
import schema from './graffiti-schema.json' with { type: 'json' };
import litterSchema from './litter-schema.json' with { type: 'json' };
import { describePhoto, validateDescribe, DescribeError } from './describe.js';
import { createReportRecorder } from './reports.js';

const BODY_LIMIT = 64 * 1024;
// Photos for /api/describe (base64 JPEG). The app shrinks them first.
const DESCRIBE_BODY_LIMIT = 12 * 1024 * 1024;
const object = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const nonblank = value => typeof value === 'string' && value.trim().length > 0;
const exactKeys = (value, keys) => object(value) && Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key));
// Captured JSON contains doubled regex backslashes after JSON decoding.
// Normalize one escaping layer; source regex intent is also recorded in shared spec section 5.
const unescapePattern = pattern => pattern.replace(/\\\\/g, '\\');
const emailPattern = new RegExp(unescapePattern(schema.contactValidation.emailRegex));
const phonePattern = new RegExp(unescapePattern(schema.contactValidation.telephoneRegex));
const category = schema.category;
const dropdown = category.fields.find(field => field.type === 'DropDownList');
const description = category.fields.find(field => field.type === 'TextArea');
const topKeys = new Set(['AppVersion','HasLocation','Location','IsAnonymous','IsPrivate','Locale','ReportItems','Contact','Geocoding','KeyValuePairs','MediaFilePaths']);

function validate(payload) {
  if (!object(payload) || Object.keys(payload).some(key => !topKeys.has(key))) return 'Invalid payload object';
  if (payload.AppVersion !== schema.AppVersion) return 'Invalid AppVersion';
  if (payload.HasLocation !== true || !exactKeys(payload.Location, ['X','Y'])) return 'Location required';
  const { X, Y } = payload.Location;
  if (typeof X !== 'number' || !Number.isFinite(X) || X < -180 || X > 180 || typeof Y !== 'number' || !Number.isFinite(Y) || Y < -90 || Y > 90) return 'Invalid coordinates';
  if (typeof payload.IsAnonymous !== 'boolean' || typeof payload.IsPrivate !== 'boolean') return 'Invalid privacy flags';
  if (!nonblank(payload.Locale)) return 'Locale required';
  const items = payload.ReportItems;
  if (!Array.isArray(items) || items.length < 2 || items.length > 4 || !items.every(item => exactKeys(item, ['Id','Value'])) || new Set(items.map(item => item.Id)).size !== items.length) return 'Invalid report items';
  const litter = litterSchema.category;
  const isLitter = items.some(item => item.Id === litter.requestTypeId && item.Value === litter.label);
  if (isLitter) {
    const text = litter.fields.find(field => field.type === 'TextArea');
    if (!items.some(item => item.Id === text.id && nonblank(item.Value))) return 'Description required';
    const choices = litter.fields.filter(field => field.type === 'DropDownList');
    const selected = new Set();
    for (const item of items) {
      if (item.Id === litter.requestTypeId || item.Id === text.id) continue;
      const field = choices.find(field => field.options.some(option => option.id === item.Id && option.label === item.Value));
      if (!field || selected.has(field.id)) return 'Invalid litter answers';
      selected.add(field.id);
    }
    if (payload.IsAnonymous && !litter.allowsAnonymous) return 'Anonymous category not allowed';
  } else {
    if (!items.some(item => item.Id === category.requestTypeId && item.Value === category.label)) return 'Graffiti category required';
    if (items.length !== 3) return 'Invalid report items';
    if (!items.some(item => dropdown.options.some(option => option.id === item.Id && option.label === item.Value))) return 'Invalid graffiti location choice';
    if (!items.some(item => item.Id === description.id && nonblank(item.Value))) return 'Description required';
  }
  if (payload.IsAnonymous) {
    if (payload.Contact !== null) return 'Anonymous Contact must be null';
  } else {
    const contact = payload.Contact;
    if (!exactKeys(contact, ['NameFirst','NameLast','Email','Telephone']) || !Object.values(contact).every(value => typeof value === 'string')) return 'Invalid contact';
    const { NameFirst, NameLast, Email, Telephone } = Object.fromEntries(Object.entries(contact).map(([key,value]) => [key,value.trim()]));
    if (!NameFirst || !NameLast || (!Email && !Telephone)) return 'Contact details required';
    if ((Email && !emailPattern.test(Email)) || (Telephone && !phonePattern.test(Telephone))) return 'Invalid contact channel';
  }
  if (Object.hasOwn(payload,'Geocoding') && payload.Geocoding !== null && !object(payload.Geocoding)) return 'Invalid Geocoding';
  if (Object.hasOwn(payload,'KeyValuePairs') && (!Array.isArray(payload.KeyValuePairs) || !payload.KeyValuePairs.every(entry => exactKeys(entry,['Key','Value']) && typeof entry.Key === 'string' && typeof entry.Value === 'string'))) return 'Invalid metadata';
  if (Object.hasOwn(payload,'MediaFilePaths')) {
    if (!Array.isArray(payload.MediaFilePaths) || !payload.MediaFilePaths.every(value => {
      if (typeof value !== 'string') return false;
      try { return new URL(value).protocol === 'https:'; } catch { return false; }
    })) return 'Invalid media URLs';
  }
  return null;
}

/**
 * options.describe: replaces describePhoto (tests use this so they never call Google).
 * options.recordReport: called with each accepted report before "received" is sent
 *   (npm start passes the spreadsheet recorder from reports.js; off by default).
 */
export function createServer(options = {}) {
  const describe = options.describe ?? describePhoto;
  const recordReport = options.recordReport ?? null;
  const server = createHttpServer({ maxHeaderSize: 8192 }, (req, res) => {
    let finished = false;
    let chunks = [];
    let size = 0;
    const reply = (code, body) => {
      if (finished || res.destroyed) return;
      finished = true;
      chunks = [];
      res.writeHead(code, {
        'Content-Type': 'application/json; charset=utf-8',
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Methods': 'POST, OPTIONS',
        'Access-Control-Allow-Headers': 'Content-Type',
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
        'Connection': 'close',
        ...(code === 405 ? { Allow: 'POST, OPTIONS' } : {})
      });
      res.end(body === null ? undefined : JSON.stringify(body));
    };
    const reject = error => reply(400, { status: 'rejected', error });
    req.on('error', () => reject('Invalid request'));
    req.on('timeout', () => { reject('Request timed out'); });
    const path = req.url?.split('?')[0];
    if (path !== '/api/submit' && path !== '/api/describe') { reply(404, { status:'rejected', error:'Not found' }); return; }
    const isDescribe = path === '/api/describe';
    const limit = isDescribe ? DESCRIBE_BODY_LIMIT : BODY_LIMIT;
    if (req.method === 'OPTIONS') { reply(204,null); return; }
    if (req.method !== 'POST') { reply(405,{ status:'rejected', error:'Method not allowed' }); return; }
    if (!/^(?:application\/json|text\/plain)(?:\s*;\s*charset=utf-8)?\s*$/i.test(req.headers['content-type'] ?? '') || req.headers['content-encoding']) { reject('Unsupported payload format'); return; }
    if (Number(req.headers['content-length']) > limit) { reject('Body too large'); return; }
    // Gemini can take several seconds; keep the socket open while it works.
    if (isDescribe) req.socket.setTimeout(90_000);
    req.on('data', chunk => {
      if (finished) return;
      size += chunk.length;
      if (size > limit) { reject('Body too large'); return; }
      chunks.push(chunk);
    });
    req.on('end', () => {
      if (finished) return;
      let payload;
      try { payload = JSON.parse(new TextDecoder('utf-8', { fatal:true }).decode(Buffer.concat(chunks))); }
      catch { reject('Invalid JSON'); return; }
      chunks = [];
      if (isDescribe) {
        const problem = validateDescribe(payload);
        if (problem) { reject(problem); return; }
        describe(payload).then(
          result => reply(200, { status: 'described', description: result.description, model: result.model }),
          err => reply(err instanceof DescribeError ? err.status : 502, { status: 'failed', error: err instanceof DescribeError ? err.message : 'Description failed' })
        );
        return;
      }
      const error = validate(payload);
      if (error) { reject(error); return; }
      if (!recordReport) { reply(200,{ status:'received' }); return; }
      // Saving never turns an accepted report into a failure.
      Promise.resolve().then(() => recordReport(payload)).catch(() => {}).finally(() => reply(200,{ status:'received' }));
    });
  });
  server.headersTimeout = 10000;
  server.requestTimeout = 15000;
  server.timeout = 10000;
  server.keepAliveTimeout = 1000;
  server.maxRequestsPerSocket = 1;
  return server;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const port = process.env.PORT === undefined ? 3000 : Number(process.env.PORT);
  if (!Number.isInteger(port) || port < 1 || port > 65535) process.exit(1);
  const server = createServer({ recordReport: createReportRecorder() });
  server.on('error', () => process.exit(1));
  server.listen(port, '0.0.0.0');
  const stop = () => { server.close(); server.closeAllConnections(); };
  process.once('SIGTERM', stop);
  process.once('SIGINT', stop);
}
