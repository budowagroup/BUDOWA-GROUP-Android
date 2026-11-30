'use strict';
const fs = require('node:fs');
const assert = require('node:assert/strict');

const manifest = JSON.parse(
  fs.readFileSync(__dirname + '/appsscript.json', 'utf8')
);
const source = fs.readFileSync(__dirname + '/Code.gs', 'utf8');
const scopes = manifest.oauthScopes;
assert.equal(manifest.timeZone, 'Europe/Warsaw');
assert.equal(manifest.runtimeVersion, 'V8');
assert.deepEqual(manifest.dependencies, {
  enabledAdvancedServices: [
    { userSymbol: 'Sheets', version: 'v4', serviceId: 'sheets' },
  ],
}, 'Keep Google Sheets API v4 enabled for effective cell formatting');
assert.ok(manifest.webapp, 'Keep the existing Web App configuration during manifest replacement');
assert.equal(manifest.webapp.executeAs, 'USER_DEPLOYING',
  'Web App must run as project deploying user');
assert.equal(manifest.webapp.access, 'ANYONE_ANONYMOUS',
  'Keep existing access so Android POST requests remain reachable; API requires a valid ID token');

assert.ok(Array.isArray(scopes), 'Explicit OAuth scopes required');
assert.equal(scopes.length, new Set(scopes).size, 'No duplicate OAuth scopes');
assert.ok(scopes.includes('https://www.googleapis.com/auth/spreadsheets'),
  'SpreadsheetApp edits require the read/write Sheets scope');
assert.ok(scopes.includes('https://www.googleapis.com/auth/script.external_request'),
  'Google ID-token validation requires UrlFetchApp');
assert.ok(!scopes.includes('https://www.googleapis.com/auth/spreadsheets.readonly'),
  'Read-only Sheets scope is insufficient for CREATE/UPDATE');
assert.ok(source.includes("getProperty('ENABLE_LIVE_WRITES') === 'true'"),
  'Write permission must default to disabled');
assert.ok(source.includes("role !== 'owner'"),
  'Only owner may read audit history');
assert.ok(source.includes("writesEnabled && adminVerified && (role === 'owner' || role === 'admin')"),
  'Owner or verified admin must satisfy the production write flag');
assert.ok(!source.includes('1pY6rcSlodNlXFRcu_UYqFnc9DB9zuIFFsoChX1Zmb_Y'),
  'TEST hours book must never be a production write target');
assert.ok(!source.includes('1l5eB0EafcIBfwosO_o5s6TYiUOvqek6uuo037DoHeGk'),
  'TEST finance book must never be a production write target');
console.log('PASS production Apps Script manifest and deployment gates');
