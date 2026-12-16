// Saves every accepted report as one spreadsheet row.
// - Always: appended to mock-backend/reports.csv (opens in Excel, Numbers or Google Sheets).
// - Also, when SHEET_WEBHOOK_URL is set: sent to a Google Sheet through the
//   Apps Script in google-sheet/Code.gs, so the sheet can be opened anywhere.
// SHEET_WEBHOOK_URL comes from the environment or mock-backend/.env (git-ignored).
// REPORTS_CSV moves the CSV elsewhere. Only failures are logged, never report contents.
import { appendFileSync, existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import graffitiSchema from './graffiti-schema.json' with { type: 'json' };
import litterSchema from './litter-schema.json' with { type: 'json' };

export const COLUMNS = [
  'Received at', 'Category', 'Description', 'Details', 'Latitude', 'Longitude', 'Map link',
  'Anonymous', 'First name', 'Last name', 'Email', 'Phone', 'Photo links'
];
const SHEET_TIMEOUT_MS = 8_000;

/** Flattens an accepted /api/submit payload into values in COLUMNS order. */
export function reportRow(payload, receivedAt = new Date()) {
  const items = payload.ReportItems ?? [];
  const litter = litterSchema.category;
  const isLitter = items.some(item => item.Id === litter.requestTypeId);
  const schema = isLitter ? litter : graffitiSchema.category;
  const textField = schema.fields.find(field => field.type === 'TextArea');
  const description = items.find(item => item.Id === textField.id)?.Value ?? '';
  // Dropdown answers, e.g. "Where is the litter located?: City Park".
  const details = [];
  for (const item of items) {
    if (item.Id === schema.requestTypeId || item.Id === textField.id) continue;
    const field = schema.fields.find(f => f.options?.some(option => option.id === item.Id));
    details.push(field ? `${field.label} ${item.Value}` : String(item.Value));
  }
  const { X: longitude, Y: latitude } = payload.Location;
  const contact = payload.Contact ?? {};
  return [
    receivedAt.toISOString(),
    schema.label,
    description,
    details.join('; '),
    latitude,
    longitude,
    `https://maps.google.com/?q=${latitude},${longitude}`,
    payload.IsAnonymous ? 'Yes' : 'No',
    contact.NameFirst ?? '',
    contact.NameLast ?? '',
    contact.Email ?? '',
    contact.Telephone ?? '',
    (payload.MediaFilePaths ?? []).join(' ')
  ];
}

/** One CSV line. Cells starting with = + - @ get a leading ' so spreadsheets don't run them as formulas. */
export function csvLine(values) {
  return values.map(value => {
    let text = String(value ?? '');
    if (typeof value === 'string' && /^[=+\-@\t\r]/.test(text)) text = "'" + text;
    return /[",\r\n]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text;
  }).join(',') + '\n';
}

/** SHEET_WEBHOOK_URL from the environment, else from mock-backend/.env. */
export function loadSheetUrl(env = process.env, envFile = new URL('./.env', import.meta.url)) {
  // Set in the environment (even empty, which turns the sheet off) wins over .env.
  if (env.SHEET_WEBHOOK_URL !== undefined) return env.SHEET_WEBHOOK_URL.trim();
  try {
    for (const line of readFileSync(envFile, 'utf8').split(/\r?\n/)) {
      const [name, ...rest] = line.trim().split('=');
      if (name.trim() === 'SHEET_WEBHOOK_URL') return rest.join('=').trim().replace(/^["']|["']$/g, '');
    }
  } catch { /* no .env */ }
  return '';
}

/**
 * Returns recordReport(payload) for server.js. It never throws: a failed save
 * is logged, and the app still gets "received".
 * options: csvFile (path or URL, null to skip), sheetUrl, fetch, log (errors only).
 */
export function createReportRecorder(options = {}) {
  const csvFile = options.csvFile !== undefined ? options.csvFile
    : (process.env.REPORTS_CSV || new URL('./reports.csv', import.meta.url));
  const sheetUrl = options.sheetUrl ?? loadSheetUrl();
  const doFetch = options.fetch ?? globalThis.fetch;
  const log = options.log ?? console;
  return async function recordReport(payload) {
    const row = reportRow(payload);
    const result = { csv: false, sheet: sheetUrl ? false : null };
    if (csvFile) {
      try {
        const path = csvFile instanceof URL ? fileURLToPath(csvFile) : csvFile;
        if (!existsSync(path)) appendFileSync(path, csvLine(COLUMNS));
        appendFileSync(path, csvLine(row));
        result.csv = true;
      } catch (error) {
        log.error(`Could not save report to CSV: ${error.message}`);
      }
    }
    if (sheetUrl) {
      try {
        // Apps Script answers with a redirect to its result; fetch follows it.
        const response = await doFetch(sheetUrl, {
          method: 'POST',
          headers: { 'Content-Type': 'text/plain;charset=utf-8' },
          body: JSON.stringify({ columns: COLUMNS, row }),
          redirect: 'follow',
          signal: AbortSignal.timeout(SHEET_TIMEOUT_MS)
        });
        const text = await response.text();
        let reply = null;
        try { reply = JSON.parse(text); } catch { /* not JSON */ }
        if (response.ok && reply?.status === 'saved') result.sheet = true;
        else log.error(`Google Sheet did not save the report (HTTP ${response.status}). Check the Apps Script deployment.`);
      } catch (error) {
        log.error(`Could not reach the Google Sheet: ${error.message}`);
      }
    }
    return result;
  };
}
