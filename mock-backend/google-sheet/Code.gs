// Spot-it report sheet. Paste this into Extensions > Apps Script of a Google
// Sheet, then Deploy > New deployment > Web app (Execute as: Me, Who has
// access: Anyone). Put the web app URL in mock-backend/.env as
// SHEET_WEBHOOK_URL=... (never commit it). mock-backend posts
// { columns: [...], row: [...] } for every accepted report.

function doPost(e) {
  try {
    var body = JSON.parse(e.postData.contents);
    if (!Array.isArray(body.row) || !Array.isArray(body.columns) || body.row.length !== body.columns.length) {
      return reply({ status: 'rejected', error: 'Expected columns and row' });
    }
    var lock = LockService.getScriptLock();
    lock.waitLock(10000);
    try {
      var sheet = SpreadsheetApp.getActiveSpreadsheet().getSheets()[0];
      if (sheet.getLastRow() === 0) {
        sheet.appendRow(body.columns);
        sheet.setFrozenRows(1);
        sheet.getRange(1, 1, 1, body.columns.length).setFontWeight('bold');
      }
      // A leading ' keeps text such as "=..." from running as a formula.
      sheet.appendRow(body.row.map(function (value) {
        return typeof value === 'string' && /^[=+\-@]/.test(value) ? "'" + value : value;
      }));
    } finally {
      lock.releaseLock();
    }
    return reply({ status: 'saved' });
  } catch (err) {
    return reply({ status: 'failed', error: String(err) });
  }
}

function reply(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj)).setMimeType(ContentService.MimeType.JSON);
}
