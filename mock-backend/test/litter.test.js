import { test } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { createServer } from '../server.js';
const load = async path => JSON.parse(await readFile(new URL(path, import.meta.url), 'utf8'));
const mapping = await load('../../knoxville-citysourced-mapping-v1.0.0.json');
const category = mapping.categories.Litter;
const graffiti = mapping.categories['Graffiti Complaint'];
const dropdowns = category.fields.filter(f => f.type === 'DropDownList');
const description = category.fields.find(f => f.type === 'TextArea');
const contact = await load('../fixtures/valid-contact.json');
const minimal = structuredClone(contact);
minimal.ReportItems = [{Id:category.requestTypeId,Value:category.label},{Id:description.id,Value:'Synthetic litter café — not a real report.'}];
const answer = o => ({Id:o.id,Value:o.label});
async function send(payload, expected = null, type = 'application/json') {
  const server = createServer();
  await new Promise(resolve => server.listen(0,'127.0.0.1',resolve));
  try {
    const result = await new Promise((resolve,reject) => {
      const req = http.request({host:'127.0.0.1',port:server.address().port,path:'/api/submit',method:'POST',headers:{'Content-Type':type}},res => {
        let text=''; res.setEncoding('utf8'); res.on('data',x => text+=x); res.on('end',()=>resolve({code:res.statusCode,body:JSON.parse(text)}));
      });
      req.setTimeout(3000,()=>req.destroy(new Error('test timeout'))); req.on('error',reject); req.end(JSON.stringify(payload));
    });
    assert.equal(result.code, expected ? 400 : 200);
    assert.deepEqual(result.body, expected ? {status:'rejected',error:expected} : {status:'received'});
  } finally { server.closeAllConnections(); await new Promise(resolve=>server.close(resolve)); }
}
const valid = (name,payload) => test(name,()=>send(payload));
function invalid(name, mutate, error='Invalid litter answers', base=minimal) {
  test(name,()=>{const p=structuredClone(base); mutate(p); return send(p,error);});
}
valid('litter minimal email only',minimal);
for (const location of [null,...dropdowns[0].options]) for (const barrel of [null,...dropdowns[1].options]) {
  const p=structuredClone(minimal); p.ReportItems.push(...[location,barrel].filter(Boolean).map(answer));
  valid(`litter choices ${location?.id ?? 'omitted'} / ${barrel?.id ?? 'omitted'}`,p);
  const reverse=structuredClone(p); reverse.ReportItems.reverse(); valid(`litter reverse choices ${location?.id ?? 'omitted'} / ${barrel?.id ?? 'omitted'}`,reverse);
}
for (const phone of ['865-555-0100','+1 (865) 555-0100','865.555.0100 x12']) {
  const p=structuredClone(minimal); p.Contact.Email=''; p.Contact.Telephone=phone; valid('litter phone-only '+phone,p);
}
{ const p=structuredClone(minimal); for(const k of ['NameFirst','NameLast','Email']) p.Contact[k]=' '+p.Contact[k]+' '; valid('litter trimmed contact',p); }
test('litter text/plain transport',()=>send(minimal,null,'text/plain; charset=utf-8'));
for(const contactValue of [null,contact.Contact]) invalid('litter forbids anonymous '+JSON.stringify(contactValue),p=>{p.IsAnonymous=true;p.Contact=contactValue;},'Anonymous category not allowed');
for(const value of [null,{},[],false,'SECRET']) invalid('litter contact shape '+JSON.stringify(value),p=>{p.Contact=value;},'Invalid contact');
for(const key of ['NameFirst','NameLast','Email','Telephone']) {
  invalid('litter missing contact '+key,p=>{delete p.Contact[key];},'Invalid contact');
  for(const value of [null,1,false]) invalid('litter nonstring contact '+key+JSON.stringify(value),p=>{p.Contact[key]=value;},'Invalid contact');
}
for(const key of ['NameFirst','NameLast']) invalid('litter blank '+key,p=>{p.Contact[key]=' ';},'Contact details required');
invalid('litter no channels',p=>{p.Contact.Email=' ';},'Contact details required');
invalid('litter valid email bad phone',p=>{p.Contact.Telephone='SECRET';},'Invalid contact channel');
invalid('litter valid phone bad email',p=>{p.Contact.Email='bad';p.Contact.Telephone='865-555-0100';},'Invalid contact channel');
invalid('litter extra contact key',p=>{p.Contact.extra='SECRET';},'Invalid contact');
for(const value of ['', ' ',null,1,false,{}]) invalid('litter invalid description '+JSON.stringify(value),p=>{p.ReportItems[1].Value=value;},'Description required');
invalid('litter category only',p=>{p.ReportItems.pop();},'Invalid report items');
invalid('litter missing description with optional',p=>{p.ReportItems[1]=answer(dropdowns[0].options[0]);},'Description required');
invalid('litter description only',p=>{p.ReportItems.shift();},'Invalid report items');
for (const value of [null,[],{},'SECRET',[null,null]]) invalid('litter items shape '+JSON.stringify(value),p=>{p.ReportItems=value;},'Invalid report items');
for (const index of [0,1]) invalid('litter duplicate item '+index,p=>{p.ReportItems.push(p.ReportItems[index]);},'Invalid report items');
for (const field of dropdowns) {
  invalid('litter two choices same field '+field.id,p=>{p.ReportItems.push(...field.options.slice(0,2).map(answer));});
  invalid('litter question not answer '+field.id,p=>{p.ReportItems.push(answer(field));});
  for (const option of field.options) {
    invalid('litter spoof label '+option.id,p=>{p.ReportItems.push({Id:option.id,Value:'SECRET'});});
    invalid('litter string option ID '+option.id,p=>{p.ReportItems.push({Id:String(option.id),Value:option.label});});
    invalid('litter null option label '+option.id,p=>{p.ReportItems.push({Id:option.id,Value:null});});
  }
}
for(const item of [{Id:0,Value:'SECRET'},{Id:graffiti.requestTypeId,Value:graffiti.label},...graffiti.fields[0].options.map(answer),...graffiti.notices.map(n=>({Id:n.id,Value:n.text}))]) invalid('litter foreign answer '+item.Id,p=>{p.ReportItems.push(item);});
for(const field of dropdowns) for(const option of field.options) invalid('graffiti rejects litter option '+option.id,p=>{p.ReportItems[1]=answer(option);},'Invalid graffiti location choice',contact);
for(const c of [graffiti,...Object.values(mapping.categories).filter(c=>!['Litter','Graffiti Complaint'].includes(c.label)),{requestTypeId:0,label:'SECRET'}]) invalid('minimal foreign category '+c.requestTypeId,p=>{p.ReportItems[0]={Id:c.requestTypeId,Value:c.label};},c===graffiti?'Invalid report items':'Graffiti category required');
invalid('litter wrong category label',p=>{p.ReportItems[0].Value='SECRET';},'Graffiti category required');
invalid('litter string category ID',p=>{p.ReportItems[0].Id=String(category.requestTypeId);},'Graffiti category required');
invalid('litter extra answer property',p=>{p.ReportItems[0].extra=true;},'Invalid report items');
invalid('litter extra top-level field',p=>{p.description='SECRET';},'Invalid payload object');
test('litter schema is complete mapping-derived with unchanged source hash',async()=>{
  const schema=await load('../litter-schema.json');
  const bytes=await readFile(new URL('../../knoxville-citysourced-mapping-v1.0.0.json',import.meta.url));
  assert.deepEqual(schema.category,category);
  assert.equal(schema.provenance.sha256,createHash('sha256').update(bytes).digest('hex'));
  assert.equal(schema.AppVersion,minimal.AppVersion);
  assert.match(schema.provenance.evidence,/historical/i);
  assert.match(schema.provenance.freshness,/unverified/i);
});
for(const name of ['valid-litter-minimal','valid-litter-location','valid-litter-barrel','valid-litter-both']) test('synthetic fixture '+name,async()=>send(await load('../fixtures/'+name+'.json')));
