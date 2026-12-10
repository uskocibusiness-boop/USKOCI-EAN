#!/usr/bin/env node
'use strict';

// Read-only DEV catalog export consumer. Input is the JSON array returned by
// schema-snapshot.sql; this program never connects to or changes a database.
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.resolve(__dirname, '..');
const DEFAULT_DIR = path.join(ROOT, 'supabase', 'schema', 'current');
const ALLOWED_SCHEMAS = new Set(['public', 'private']);

function digest(value, algorithm) {
  return crypto.createHash(algorithm).update(value, 'utf8').digest('hex');
}

function filename(row) {
  const slug = `${row.schema}.${row.name}`.replace(/[^a-zA-Z0-9_.-]/g, '_').slice(0, 100);
  return `${slug}__${digest(row.identity, 'sha256').slice(0, 16)}.sql`;
}

function validateRow(row) {
  if (!row || !ALLOWED_SCHEMAS.has(row.schema) || typeof row.name !== 'string' ||
      typeof row.identity !== 'string' || typeof row.definition !== 'string' ||
      !['f', 'p', 'w'].includes(row.kind) || !Array.isArray(row.acl) ||
      typeof row.owner !== 'string' || !/^[a-f0-9]{32}$/.test(row.md5)) {
    throw new Error('Invalid catalog row');
  }
  if (digest(row.definition, 'md5') !== row.md5) {
    throw new Error(`Catalog md5 mismatch: ${row.identity}`);
  }
  if (!row.identity.startsWith(`${row.schema}.${row.name}(`)) {
    throw new Error(`Catalog identity mismatch: ${row.identity}`);
  }
}

function capture(rows, outDir, expectedCount) {
  if (!Array.isArray(rows) || !Number.isInteger(expectedCount) || expectedCount <= 0) {
    throw new Error('Expected a JSON array and a positive --expected count');
  }
  if (rows.length !== expectedCount) {
    throw new Error(`Incomplete capture: ${rows.length}/${expectedCount} routines`);
  }
  const seen = new Set();
  const files = new Set();
  const entries = rows.map((row) => {
    validateRow(row);
    if (seen.has(row.identity)) throw new Error(`Duplicate identity: ${row.identity}`);
    seen.add(row.identity);
    const file = filename(row);
    if (files.has(file)) throw new Error(`Filename collision: ${file}`);
    files.add(file);
    return {
      identity: row.identity, schema: row.schema, name: row.name, kind: row.kind,
      owner: row.owner, acl: row.acl, aclRaw: row.acl_raw ?? null,
      file, md5: row.md5, sha256: digest(row.definition, 'sha256'),
      definition: row.definition,
    };
  }).sort((a, b) => a.identity.localeCompare(b.identity, 'en'));
  fs.mkdirSync(outDir, { recursive: true });
  for (const entry of entries) fs.writeFileSync(path.join(outDir, entry.file), entry.definition, 'utf8');
  const manifest = {
    format: 1,
    source: 'Supabase DEV pg_catalog read-only SELECT; public/private, non-extension functions/procedures',
    project: 'leqcwgzvjsxugfgzdmth',
    expectedCount,
    capturedCount: entries.length,
    entries: entries.map(({ definition, ...metadata }) => metadata),
  };
  fs.writeFileSync(path.join(outDir, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
  verify(outDir);
  return manifest;
}

function verify(outDir) {
  const manifest = JSON.parse(fs.readFileSync(path.join(outDir, 'manifest.json'), 'utf8'));
  if (manifest.format !== 1 || manifest.project !== 'leqcwgzvjsxugfgzdmth' ||
      manifest.entries.length !== manifest.expectedCount ||
      manifest.capturedCount !== manifest.expectedCount) {
    throw new Error('Incomplete or invalid manifest');
  }
  const listed = new Set();
  for (const entry of manifest.entries) {
    if (listed.has(entry.file) || entry.file !== filename(entry) || path.basename(entry.file) !== entry.file) {
      throw new Error(`Invalid or duplicate file: ${entry.file}`);
    }
    listed.add(entry.file);
    const definition = fs.readFileSync(path.join(outDir, entry.file), 'utf8');
    if (digest(definition, 'md5') !== entry.md5 || digest(definition, 'sha256') !== entry.sha256) {
      throw new Error(`Definition changed: ${entry.identity}`);
    }
  }
  const actual = fs.readdirSync(outDir).filter((name) => name.endsWith('.sql'));
  if (actual.length !== listed.size || actual.some((name) => !listed.has(name))) {
    throw new Error('Snapshot has missing or unlisted SQL files');
  }
  return manifest;
}

function main(args) {
  const command = args[0];
  const option = (name, fallback) => {
    const index = args.indexOf(name);
    return index < 0 ? fallback : args[index + 1];
  };
  const outDir = path.resolve(option('--out', DEFAULT_DIR));
  if (command === 'capture') {
    const input = option('--input');
    const expectedCount = Number(option('--expected'));
    if (!input) throw new Error('Usage: capture --input catalog.json --expected N [--out dir]');
    const rows = JSON.parse(fs.readFileSync(input, 'utf8'));
    const manifest = capture(rows, outDir, expectedCount);
    process.stdout.write(`Captured and verified ${manifest.capturedCount} routines\n`);
  } else if (command === 'verify') {
    const manifest = verify(outDir);
    process.stdout.write(`Verified ${manifest.capturedCount} routines\n`);
  } else {
    throw new Error('Usage: schema-snapshot.cjs capture|verify [options]');
  }
}

if (require.main === module) {
  try { main(process.argv.slice(2)); }
  catch (error) { process.stderr.write(`${error.message}\n`); process.exitCode = 1; }
}

module.exports = { capture, verify, filename };
