import { test } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import net from 'node:net';
import { mkdtemp, readFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawn } from 'node:child_process';
const load = (name) => readFile(new URL('../' + name, import.meta.url), 'utf8').then(JSON.parse);
const anonymous = await load('fixtures/valid-anonymous.json');
const contact = await load('fixtures/valid-contact.json');
const schema = await load('graffiti-schema.json');
let module;
try { module = await import('../server.js'); } catch (error) { if (error.code !== 'ERR_MODULE_NOT_FOUND') throw error; }
function request(port, body, method = 'POST', path = '/api/submit', headers = {}) {
  return new Promise((resolve, reject) => {
    const req = http.request({ host: '127.0.0.1', port, method, path, headers: { 'Content-Type': 'application/json', ...headers } }, res => {
      let text = ''; res.setEncoding('utf8'); res.on('data', chunk => text += chunk);
      res.on('end', () => resolve({ code: res.statusCode, text, headers: res.headers }));
    });
    req.setTimeout(3000, () => req.destroy(new Error('test timeout')));
    req.on('error', reject); req.end(typeof body === 'string' ? body : JSON.stringify(body));
  });
}
async function withServer(fn) {
  assert.equal(typeof module?.createServer, 'function', 'mock HTTP server feature is missing');
  const server = module.createServer();
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  try { await fn(server.address().port, server); }
  finally { server.closeAllConnections(); await new Promise(resolve => server.close(resolve)); }
}
function valid(name, body) { test(name, () => withServer(async port => {
  const r = await request(port, body); assert.equal(r.code, 200); assert.equal(r.text, '{"status":"received"}');
})); }
function invalid(name, mutate, base = anonymous) { test(name, () => withServer(async port => {
  const p = structuredClone(base); const body = mutate(p) ?? p;
  const r = await request(port, body); assert.equal(r.code, 400); const data = JSON.parse(r.text);
  assert.deepEqual(Object.keys(data), ['status', 'error']); assert.equal(data.status, 'rejected');
  assert.equal(typeof data.error, 'string'); assert.ok(data.error.length < 100); assert.ok(!data.error.includes('SECRET'));
})); }
valid('anonymous fixture', anonymous); valid('contact email fixture', contact);
for (const choice of schema.category.fields[0].options) { const p = structuredClone(anonymous); p.ReportItems[1] = { Id: choice.id, Value: choice.label }; valid('choice ' + choice.id, p); }
for (const key of ['AppVersion','Location','HasLocation','IsAnonymous','IsPrivate','Locale','ReportItems','Contact']) invalid('missing ' + key, p => { delete p[key]; });
for (const [key, values] of Object.entries({ AppVersion: ['3654',true,null,3655], HasLocation: [false,1,null], IsAnonymous: [1,'true',null], IsPrivate: [0,'false',null], Locale: ['', '  ',null,2] })) for (const value of values) invalid('invalid ' + key + ' ' + JSON.stringify(value), p => { p[key] = value; });
for (const axis of ['X','Y']) for (const value of [null,true,'35',axis === 'X' ? 181 : 91,axis === 'X' ? -181 : -91]) invalid('coordinate ' + axis + ' ' + JSON.stringify(value), p => { p.Location[axis] = value; });
for (const value of [null,[],false,'location',{}]) invalid('Location shape ' + JSON.stringify(value), p => { p.Location = value; });
for (const [x,y] of [[-180,-90],[180,90],[0,0]]) { const p=structuredClone(anonymous); p.Location={X:x,Y:y}; valid('coordinate boundary ' + x, p); }
invalid('nonfinite numeric literal', () => JSON.stringify(anonymous).replace('-83.92','1e999'));
invalid('missing category', p => { p.ReportItems.splice(0,1); });
invalid('missing description', p => { p.ReportItems.pop(); });
invalid('blank description', p => { p.ReportItems[2].Value = '  '; });
invalid('wrong description type', p => { p.ReportItems[2].Value = 1; });
invalid('missing dropdown', p => { p.ReportItems.splice(1,1); });
// The Litter substitution below retains a graffiti option: this is still a rejected mixed-category report.
for (const [id,label] of [[1063426,'Litter'],[1046182,'Lot Complaint Overgrown/Trash'],[1046188,'Trash Pickup Missed']]) invalid('reject category ' + id, p => { p.ReportItems[0]={Id:id,Value:label}; });
for (const id of [1048866,1048864,0,'1048873']) invalid('reject option id ' + id, p => { p.ReportItems[1].Id=id; });
invalid('wrong option label', p => { p.ReportItems[1].Value='SECRET'; });
invalid('wrong category label', p => { p.ReportItems[0].Value='Graffiti'; });
invalid('duplicate item', p => { p.ReportItems.push(p.ReportItems[0]); });
invalid('duplicate replaces option', p => { p.ReportItems[1]=p.ReportItems[0]; });
for (const value of [null,{},'items',[null,{},{}]]) invalid('ReportItems shape ' + JSON.stringify(value), p => { p.ReportItems=value; });
invalid('anonymous populated contact', p => { p.Contact=contact.Contact; });
for (const value of [null,[],{},'contact']) invalid('nonanonymous contact shape ' + JSON.stringify(value), p => { p.Contact=value; },contact);
for (const key of ['NameFirst','NameLast','Email','Telephone']) {
  invalid('missing contact ' + key, p => { delete p.Contact[key]; },contact);
  invalid('contact nonstring ' + key, p => { p.Contact[key]=1; },contact);
}
for (const key of ['NameFirst','NameLast']) invalid('blank ' + key, p => { p.Contact[key]='  '; },contact);
invalid('no contact channel', p => { p.Contact.Email=' '; },contact);
for (const email of ['not-an-email','a b@example.org','a@example','a@example.org SECRET','a@bXorg']) invalid('bad email ' + email, p => { p.Contact.Email=email; p.Contact.Telephone='865-555-0100'; },contact);
for (const phone of ['123','SECRET','865abcdef5550100']) invalid('bad telephone ' + phone, p => { p.Contact.Telephone=phone; },contact);
for (const phone of ['865-555-0100','+1 (865) 555-0100','865.555.0100 x12']) { const p=structuredClone(contact); p.Contact.Email=''; p.Contact.Telephone=phone; valid('phone-only ' + phone,p); }
{ const p=structuredClone(contact); p.Contact.NameFirst=' Example '; p.Contact.Email=' student@example.org '; valid('trim contact compatibility',p); }
for (const value of [[],1,'geo',false]) invalid('Geocoding type ' + JSON.stringify(value), p => { p.Geocoding=value; });
{ const p=structuredClone(anonymous); delete p.Geocoding; delete p.KeyValuePairs; delete p.MediaFilePaths; valid('optional metadata absent',p); }
{ const p=structuredClone(anonymous); p.Geocoding={opaque:{unverified:true}}; p.KeyValuePairs=[{Key:'Synthetic',Value:'demo only'}]; p.MediaFilePaths=['https://example.org/synthetic.jpg']; valid('synthetic opaque metadata never fetched',p); }
for (const value of [null,{},['x'],[{Key:'x'}],[{Key:1,Value:'x'}],[{Key:'x',Value:2}],[{Key:'x',Value:'y',extra:1}]]) invalid('metadata shape ' + JSON.stringify(value), p => { p.KeyValuePairs=value; });
for (const value of [null,{},[1],['http://example.org/x'],['file:///x'],['blob:https://example.org/x'],['not a URL']]) invalid('media shape ' + JSON.stringify(value), p => { p.MediaFilePaths=value; });
invalid('unknown top level field', p => { p.description='SECRET'; });
invalid('extra report item field', p => { p.ReportItems[0].extra=true; });
for (const body of ['{','null','[]','true','"SECRET"','{"__proto__":{}}']) invalid('invalid JSON/object ' + body, () => body);
for (const type of ['application/json; charset=utf-8','text/plain','text/plain; charset=utf-8','text/plain;charset=UTF-8']) test('UTF-8 JSON transport ' + type, () => withServer(async port => {
  const payload=structuredClone(anonymous); payload.ReportItems[2].Value='Synthetic graffiti café — demonstration only.';
  const r=await request(port,payload,'POST','/api/submit',{'Content-Type':type});
  assert.equal(r.code,200); assert.equal(r.text,'{"status":"received"}');
}));
test('compressed JSON transports remain rejected', () => withServer(async port => {
  for (const type of ['application/json','text/plain;charset=UTF-8']) for (const encoding of ['gzip','br','deflate']) {
    const r=await request(port,anonymous,'POST','/api/submit',{'Content-Type':type,'Content-Encoding':encoding});
    assert.equal(r.code,400); assert.deepEqual(JSON.parse(r.text),{status:'rejected',error:'Unsupported payload format'});
  }
}));
test('transport, CORS, no health endpoint', () => withServer(async port => {
  for (const type of ['application/x-www-form-urlencoded','multipart/form-data','text/plain; charset=iso-8859-1','application/json; charset=iso-8859-1','text/plain; boundary=example']) assert.equal((await request(port,anonymous,'POST','/api/submit',{'Content-Type':type})).code,400);
  const preflight=await request(port,'','OPTIONS'); assert.equal(preflight.code,204); assert.equal(preflight.headers['access-control-allow-origin'],'*'); assert.equal(preflight.headers['access-control-allow-credentials'],undefined);
  const success=await request(port,anonymous); assert.equal(success.headers['access-control-allow-origin'],'*');
  for (const method of ['GET','PUT','DELETE','HEAD']) assert.equal((await request(port,'',method)).code,405);
  for (const path of ['/health','/','/api/other','/api/submit/']) assert.equal((await request(port,'','GET',path)).code,404);
}));
test('64KiB boundary and streamed overflow reject with 400', () => withServer(async port => {
  const text=JSON.stringify(anonymous); const exact=text+' '.repeat(65536-Buffer.byteLength(text));
  assert.equal((await request(port,exact)).code,200);
  const r=await request(port,exact+' '); assert.equal(r.code,400); assert.deepEqual(JSON.parse(r.text),{status:'rejected',error:'Body too large'});
  const r2=await request(port,exact+' ', 'POST','/api/submit',{'Content-Length':'65537'}); assert.equal(r2.code,400);
}));
test('timeouts are bounded', () => withServer(async (port,server) => {
  assert.ok(server.headersTimeout>0 && server.headersTimeout<=15000);
  assert.ok(server.requestTimeout>0 && server.requestTimeout<=15000);
  assert.ok(server.timeout>0 && server.timeout<=15000);
  assert.ok(server.keepAliveTimeout>0 && server.keepAliveTimeout<=5000);
}));
test('production architecture only imports server HTTP and local schema: no outgoing client, logs, or writes', async () => {
  const source=await readFile(new URL('../server.js',import.meta.url),'utf8');
  const imports=[...source.matchAll(/from\s+['"]([^'"]+)/g)].map(m=>m[1]);
  assert.deepEqual(imports.sort(),['./describe.js','./graffiti-schema.json','./litter-schema.json','./reports.js','node:http','node:url'].sort());
  // Accepted reports are saved only by reports.js: a local CSV plus the configured Google Sheet URL; no other host.
  const reports=await readFile(new URL('../reports.js',import.meta.url),'utf8');
  assert.deepEqual([...reports.matchAll(/https?:\/\/[^'"`\s]+/g)].map(m=>m[0]),['https://maps.google.com/?q=${latitude},${longitude}']);
  assert.doesNotMatch(source,/\b(fetch|request|connect|writeFile|appendFile|console|eval|require)\s*[.(]/);
  // /api/describe's only outgoing call is to Google's Gemini API; nothing is logged or written.
  const describe=await readFile(new URL('../describe.js',import.meta.url),'utf8');
  assert.deepEqual([...describe.matchAll(/from\s+['"]([^'"]+)/g)].map(m=>m[1]),['node:fs']);
  assert.deepEqual([...describe.matchAll(/https?:\/\/[^'"`\s]+/g)].map(m=>m[0]),['https://generativelanguage.googleapis.com/v1beta/models/']);
  assert.doesNotMatch(describe,/\b(writeFile|appendFile|console|eval|require)\s*[.(]/);
});
test('CLI honors PORT and 0.0.0.0; requests and contact generate no stdout/stderr', async () => {
  const reservation=net.createServer(); await new Promise(r=>reservation.listen(0,'127.0.0.1',r)); const port=reservation.address().port; await new Promise(r=>reservation.close(r));
  const csv=join(await mkdtemp(join(tmpdir(),'spotit-cli-')),'reports.csv');
  const child=spawn(process.execPath,['server.js'],{cwd:new URL('..',import.meta.url),env:{...process.env,PORT:String(port),REPORTS_CSV:csv,SHEET_WEBHOOK_URL:''},stdio:['ignore','pipe','pipe']});
  const closed=new Promise(r=>child.once('close',r));
  let output=''; child.stdout.on('data',b=>output+=b); child.stderr.on('data',b=>output+=b);
  try {
    let ready=false; for(let i=0;i<60;i++) { try { await request(port,'','GET'); ready=true; break; } catch { await new Promise(r=>setTimeout(r,25)); } }
    assert.ok(ready,'CLI server must listen');
    assert.equal((await request(port,contact)).code,200);
    assert.equal((await request(port,await load('fixtures/valid-litter-minimal.json'))).code,200);
    assert.equal((await request(port,'SECRET')).code,400);
  } finally { child.kill('SIGTERM'); await closed; }
  assert.equal(output,'');
  assert.equal((await readFile(csv,'utf8')).trim().split('\n').length,3,'header + the 2 accepted reports');
});
