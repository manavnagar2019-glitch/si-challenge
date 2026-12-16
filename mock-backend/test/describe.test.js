import { test } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { createServer } from '../server.js';
import { describePhoto, loadApiKey, DescribeError, MODEL_NAME, FALLBACK_MODEL_NAME } from '../describe.js';

const photo = { category: 'graffiti', mimeType: 'image/jpeg', imageBase64: Buffer.from('not really a jpeg but fine').toString('base64') };

function post(port, body, path = '/api/describe') {
  return new Promise((resolve, reject) => {
    const req = http.request({ host: '127.0.0.1', port, method: 'POST', path, headers: { 'Content-Type': 'application/json' } }, res => {
      let text = ''; res.setEncoding('utf8'); res.on('data', c => text += c);
      res.on('end', () => resolve({ code: res.statusCode, body: JSON.parse(text) }));
    });
    req.on('error', reject); req.end(typeof body === 'string' ? body : JSON.stringify(body));
  });
}
async function withServer(options, fn) {
  const server = createServer(options);
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  try { await fn(server.address().port); } finally { server.closeAllConnections(); await new Promise(r => server.close(r)); }
}
const geminiReply = (text, finishReason = 'STOP') => ({ ok: true, status: 200, json: async () => ({ candidates: [{ finishReason, content: { parts: [{ text }] } }] }) });

test('describe route returns the description', () => withServer({ describe: async body => ({ description: `A ${body.category} tag.`, model: 'fake' }) }, async port => {
  const r = await post(port, photo);
  assert.equal(r.code, 200);
  assert.deepEqual(r.body, { status: 'described', description: 'A graffiti tag.', model: 'fake' });
}));

test('describe route rejects bad input', () => withServer({ describe: async () => assert.fail('should not run') }, async port => {
  for (const bad of [{ ...photo, category: 'pothole' }, { ...photo, mimeType: 'text/plain' }, { ...photo, imageBase64: '' }, { ...photo, imageBase64: 'not base64!!!!!!!' }, []]) {
    const r = await post(port, bad);
    assert.equal(r.code, 400); assert.equal(r.body.status, 'rejected');
  }
}));

test('describe route reports a missing key as 503', () => withServer({ describe: () => describePhoto(photo, { apiKey: '' }) }, async port => {
  const r = await post(port, photo);
  assert.equal(r.code, 503); assert.equal(r.body.status, 'failed'); assert.match(r.body.error, /GEMINI_API_KEY/);
}));

test('submit route still works alongside describe', () => withServer({}, async port => {
  const r = await post(port, {}, '/api/submit');
  assert.equal(r.code, 400);
}));

test('describePhoto sends the prompt and photo with the key in a header', async () => {
  let seen;
  const out = await describePhoto({ ...photo, category: 'litter' }, { apiKey: 'k', fetchImpl: async (url, init) => { seen = { url, init }; return geminiReply('Cans on grass.'); } });
  assert.deepEqual(out, { description: 'Cans on grass.', model: MODEL_NAME });
  assert.ok(seen.url.endsWith(`${MODEL_NAME}:generateContent`));
  assert.equal(seen.init.headers['x-goog-api-key'], 'k');
  const sent = JSON.parse(seen.init.body);
  assert.match(sent.contents[0].parts[0].text, /User-selected category: litter\./);
  assert.equal(sent.contents[0].parts[1].inline_data.data, photo.imageBase64);
});

test('describePhoto falls back on 429 and 503', async () => {
  for (const status of [429, 503]) {
    const calls = [];
    const out = await describePhoto(photo, { apiKey: 'k', fetchImpl: async url => { calls.push(url); return calls.length === 1 ? { ok: false, status } : geminiReply('Blue tag.'); } });
    assert.equal(out.model, FALLBACK_MODEL_NAME);
    assert.equal(JSON.parse(JSON.stringify(calls)).length, 2);
  }
});

test('describePhoto does not fall back on other errors and rejects blocked output', async () => {
  await assert.rejects(describePhoto(photo, { apiKey: 'k', fetchImpl: async () => ({ ok: false, status: 400 }) }), DescribeError);
  await assert.rejects(describePhoto(photo, { apiKey: 'k', fetchImpl: async () => geminiReply('x', 'SAFETY') }), /blocked/);
  await assert.rejects(describePhoto(photo, { apiKey: 'k', fetchImpl: async () => geminiReply('word '.repeat(61)) }), /overlong/);
});

test('loadApiKey prefers the environment', () => {
  assert.equal(loadApiKey({ GEMINI_API_KEY: ' abc ' }), 'abc');
  assert.equal(loadApiKey({}, new URL('file:///nonexistent/.env')), '');
});
