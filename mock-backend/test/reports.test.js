import { test } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { mkdtemp, readFile, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createServer } from '../server.js';
import { COLUMNS, createReportRecorder, csvLine, loadSheetUrl, reportRow } from '../reports.js';

const load = name => readFile(new URL('../' + name, import.meta.url), 'utf8').then(JSON.parse);
const graffiti = await load('fixtures/valid-contact.json');
const litter = await load('fixtures/valid-litter-both.json');
const quiet = { log() {}, error() {} };

function post(port, body) {
  return new Promise((resolve, reject) => {
    const req = http.request({ host: '127.0.0.1', port, method: 'POST', path: '/api/submit', headers: { 'Content-Type': 'application/json' } }, res => {
      let text = ''; res.setEncoding('utf8'); res.on('data', c => text += c); res.on('end', () => resolve({ code: res.statusCode, text }));
    });
    req.on('error', reject); req.end(JSON.stringify(body));
  });
}
async function withServer(options, fn) {
  const server = createServer(options);
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  try { await fn(server.address().port); } finally { server.closeAllConnections(); await new Promise(r => server.close(r)); }
}

test('litter row has category, description and answers', () => {
  const row = reportRow(litter, new Date('2026-12-16T12:00:00Z'));
  assert.equal(row.length, COLUMNS.length);
  assert.equal(row[0], '2026-12-16T12:00:00.000Z');
  assert.equal(row[1], 'Litter');
  assert.equal(row[2], 'Synthetic litter demonstration; not a real report.');
  assert.match(row[3], /Where is the litter located\? City Park/);
  assert.match(row[3], /Overflowing/);
  assert.equal(row[4], 35.96); assert.equal(row[5], -83.92);
  assert.equal(row[6], 'https://maps.google.com/?q=35.96,-83.92');
  assert.deepEqual(row.slice(7, 11), ['No', 'Example', 'Student', 'student@example.org']);
});

test('graffiti row', () => {
  const row = reportRow(graffiti);
  assert.equal(row[1], 'Graffiti Complaint');
  assert.ok(row[2].length > 0);
  assert.ok(row[3].length > 0);
});

test('csv escapes quotes, commas and formulas', () => {
  assert.equal(csvLine(['a,b', 'say "hi"', '=SUM(A1)', 3]), '"a,b","say ""hi""",\'=SUM(A1),3\n');
});

test('sheet URL from env or .env file', async () => {
  assert.equal(loadSheetUrl({ SHEET_WEBHOOK_URL: ' https://x.test/a ' }), 'https://x.test/a');
  const dir = await mkdtemp(join(tmpdir(), 'spotit-'));
  const file = join(dir, '.env');
  await writeFile(file, 'OTHER=1\nSHEET_WEBHOOK_URL="https://script.google.com/macros/s/abc/exec"\n');
  assert.equal(loadSheetUrl({}, file), 'https://script.google.com/macros/s/abc/exec');
  assert.equal(loadSheetUrl({}, join(dir, 'missing')), '');
  assert.equal(loadSheetUrl({ SHEET_WEBHOOK_URL: '' }, file), '', 'empty env turns the sheet off');
});

test('accepted reports go to CSV and the sheet; app still gets received', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'spotit-'));
  const csvFile = join(dir, 'reports.csv');
  const sent = [];
  const fetch = async (url, init) => { sent.push({ url, body: JSON.parse(init.body) }); return new Response('{"status":"saved"}'); };
  const recordReport = createReportRecorder({ csvFile, sheetUrl: 'https://sheet.test/exec', fetch, log: quiet });
  await withServer({ recordReport }, async port => {
    assert.deepEqual(await post(port, litter), { code: 200, text: '{"status":"received"}' });
    assert.deepEqual(await post(port, graffiti), { code: 200, text: '{"status":"received"}' });
    const bad = await post(port, { ...litter, AppVersion: 1 });
    assert.equal(bad.code, 400);
  });
  const lines = (await readFile(csvFile, 'utf8')).trim().split('\n');
  assert.equal(lines.length, 3, 'header + 2 accepted reports, rejected one not saved');
  assert.ok(lines[0].startsWith('Received at,Category,Description'));
  assert.equal(sent.length, 2);
  assert.equal(sent[0].url, 'https://sheet.test/exec');
  assert.deepEqual(sent[0].body.columns, COLUMNS);
  assert.equal(sent[0].body.row[1], 'Litter');
});

test('a broken sheet does not fail the report', async () => {
  const recordReport = createReportRecorder({ csvFile: null, sheetUrl: 'https://sheet.test/exec', fetch: async () => { throw new Error('offline'); }, log: quiet });
  assert.deepEqual(await recordReport(litter), { csv: false, sheet: false });
  await withServer({ recordReport: async () => { throw new Error('boom'); } }, async port => {
    assert.deepEqual(await post(port, litter), { code: 200, text: '{"status":"received"}' });
  });
});
