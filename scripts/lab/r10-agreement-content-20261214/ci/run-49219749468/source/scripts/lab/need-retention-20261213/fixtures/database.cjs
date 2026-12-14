'use strict';

// Relational regression fixture, NOT a native Supabase/PostGIS qualification.
// Application functions and relational constraints come from the exact 771
// postimage already qualified in native run 49140327354. Only managed platform
// surfaces and unavailable PostGIS types are local execution seams. A spatial
// operation raises instead of inventing successful geographic validation.
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const { pgcrypto } = require('@electric-sql/pglite/contrib/pgcrypto');

const root = path.resolve(__dirname, '../../../..');
const relativeBaseline = 'scripts/lab/fresh-install-20261211/ci/run-49140327354/isolated-candidate-application.sql';
const baselineSha256 = 'e7914e6b75a19fbb2d6007ea8f6266be2a134ee5f5993670f866b5d3fc1e181a';
const sha256 = input => crypto.createHash('sha256').update(input).digest('hex');
const functionPattern = /^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) [\s\S]*?\$(?:function|procedure)\$;/gm;
const spatialIndexes = new Set([
  'rs_district_boundary_geom_gist', 'needs_approx_geog_idx',
  'needs_open_geog_idx', 'worker_match_preferences_geog_idx',
]);

function statements(sql) {
  const result = [];
  let start = 0, quoted = null, dollar = null, lineComment = false, blockDepth = 0;
  for (let i = 0; i < sql.length; i++) {
    const c = sql[i], next = sql[i + 1];
    if (lineComment) { if (c === '\n') lineComment = false; continue; }
    if (blockDepth) {
      if (c === '/' && next === '*') { blockDepth++; i++; }
      else if (c === '*' && next === '/') { blockDepth--; i++; }
      continue;
    }
    if (dollar) {
      if (sql.startsWith(dollar, i)) { i += dollar.length - 1; dollar = null; }
      continue;
    }
    if (quoted) {
      if (quoted.escape && c === '\\') { i++; continue; }
      if (c === quoted.char) {
        if (next === quoted.char) i++;
        else quoted = null;
      }
      continue;
    }
    if (c === '-' && next === '-') { lineComment = true; i++; continue; }
    if (c === '/' && next === '*') { blockDepth = 1; i++; continue; }
    if (c === '\'' || c === '"') {
      quoted = { char: c, escape: c === '\'' && /[Ee]/.test(sql[i - 1] || '') && !/[\w$]/.test(sql[i - 2] || '') };
      continue;
    }
    if (c === '$') {
      const tag = sql.slice(i).match(/^\$(?:[A-Za-z_][A-Za-z0-9_]*)?\$/);
      if (tag) { dollar = tag[0]; i += dollar.length - 1; continue; }
    }
    if (c === ';') { result.push(sql.slice(start, i + 1)); start = i + 1; }
  }
  assert.equal(quoted, null, 'complete SQL quoting');
  assert.equal(dollar, null, 'complete SQL dollar body');
  assert.equal(blockDepth, 0, 'complete SQL block comment');
  const clean = s => s.replace(/^(?:\s|--[^\n]*(?:\n|$)|\/\*[\s\S]*?\*\/)*/, '').trim();
  assert.equal(clean(sql.slice(start)), '', 'all statements are terminated');
  return result.map(clean).filter(Boolean);
}

function source() {
  // During parallel implementation the retention worktree predates WI70. The
  // explicit override may locate the combined worktree, but cannot change the
  // admitted SQL bytes. Final integrated source uses this repository directly.
  const baselineRoot = process.env.USKOCI_RETENTION_BASELINE_ROOT || root;
  const bytes = fs.readFileSync(path.join(baselineRoot, relativeBaseline));
  assert.equal(sha256(bytes), baselineSha256, 'exact qualified 771 source required');
  const sql = bytes.toString('utf8');
  const lines = statements(sql);
  const functions = lines.filter(s => /^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) /.test(s));
  const tables = lines.filter(s => /^CREATE TABLE "(?:public|private|rls_private)"\./.test(s));
  assert.equal(tables.length, 159, 'qualified relational source census');
  assert.equal(functions.length, 771, 'all 771 qualified application routines');
  return { sql, functions, tables, lines };
}

function definition(sql, name) {
  const matches = [...sql.matchAll(functionPattern)].map(m => m[0])
    .filter(s => s.startsWith(`CREATE OR REPLACE FUNCTION ${name}(`));
  assert.equal(matches.length, 1, `${name}: unique exact definition`);
  return matches[0];
}

const platform = `
CREATE SCHEMA private; CREATE SCHEMA rls_private; CREATE SCHEMA auth;
CREATE SCHEMA storage; CREATE SCHEMA realtime; CREATE SCHEMA extensions;
CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
CREATE ROLE authenticator; CREATE ROLE supabase_auth_admin;
CREATE ROLE supabase_storage_admin; CREATE ROLE supabase_admin;
GRANT USAGE ON SCHEMA auth,storage,realtime TO anon,authenticated,authenticator,service_role;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE auth.users(id uuid PRIMARY KEY,email text,phone text,
 raw_user_meta_data jsonb DEFAULT '{}',raw_app_meta_data jsonb DEFAULT '{}',
 is_anonymous boolean DEFAULT false,deleted_at timestamptz,banned_until timestamptz,
 email_confirmed_at timestamptz,confirmed_at timestamptz,created_at timestamptz DEFAULT now(),
 updated_at timestamptz DEFAULT now(),last_sign_in_at timestamptz);
CREATE TABLE auth.identities(id uuid PRIMARY KEY,user_id uuid REFERENCES auth.users(id),
 identity_data jsonb,provider text,provider_id text,created_at timestamptz DEFAULT now(),updated_at timestamptz DEFAULT now());
CREATE TABLE auth.sessions(id uuid PRIMARY KEY,user_id uuid REFERENCES auth.users(id),
 created_at timestamptz DEFAULT now(),updated_at timestamptz DEFAULT now(),not_after timestamptz,
 factor_id uuid,aal text);
CREATE TABLE auth.refresh_tokens(id bigint PRIMARY KEY,token text,user_id text,
 session_id uuid REFERENCES auth.sessions(id),revoked boolean,parent text,
 created_at timestamptz DEFAULT now(),updated_at timestamptz DEFAULT now());
CREATE TABLE storage.buckets(id text PRIMARY KEY,name text,public boolean DEFAULT false,
 file_size_limit bigint,allowed_mime_types text[],owner_id text);
CREATE TABLE storage.objects(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),bucket_id text REFERENCES storage.buckets(id),
 name text,metadata jsonb,owner uuid,owner_id text,created_at timestamptz DEFAULT now(),updated_at timestamptz DEFAULT now());
CREATE TABLE realtime.messages(id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,topic text,
 payload jsonb,event text,extension text,private boolean DEFAULT true);
CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb $$;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT nullif(auth.jwt()->>'sub','')::uuid $$;
CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS $$
 SELECT auth.jwt()->>'role' $$;
CREATE FUNCTION storage.foldername(text) RETURNS text[] LANGUAGE sql IMMUTABLE AS $$
 SELECT (string_to_array($1,'/'))[1:array_length(string_to_array($1,'/'),1)-1] $$;
CREATE FUNCTION storage.filename(text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
 SELECT (string_to_array($1,'/'))[array_length(string_to_array($1,'/'),1)] $$;
CREATE DOMAIN extensions.geometry AS text;
CREATE DOMAIN extensions.geography AS text;
CREATE FUNCTION extensions.st_makepoint(double precision,double precision) RETURNS extensions.geometry
 LANGUAGE plpgsql IMMUTABLE STRICT AS $$BEGIN RAISE EXCEPTION 'NATIVE_POSTGIS_REQUIRED';END$$;
CREATE FUNCTION extensions.st_setsrid(extensions.geometry,integer) RETURNS extensions.geometry
 LANGUAGE plpgsql IMMUTABLE STRICT AS $$BEGIN RAISE EXCEPTION 'NATIVE_POSTGIS_REQUIRED';END$$;
CREATE FUNCTION extensions.st_isvalid(extensions.geometry) RETURNS boolean
 LANGUAGE plpgsql IMMUTABLE STRICT AS $$BEGIN RAISE EXCEPTION 'NATIVE_POSTGIS_REQUIRED';END$$;
CREATE FUNCTION extensions.st_isempty(extensions.geometry) RETURNS boolean
 LANGUAGE plpgsql IMMUTABLE STRICT AS $$BEGIN RAISE EXCEPTION 'NATIVE_POSTGIS_REQUIRED';END$$;
`;

async function execute(db, sql, label) {
  try { await db.exec(sql); }
  catch (error) {
    // Do not dump the full 3MB application source or fixture row values.
    const failure = new Error(`${label}: ${error.code || 'SQL'} ${error.message}`);
    failure.cause = { code: error.code, position: error.position };
    throw failure;
  }
}

function candidateSources() {
  const directory = path.resolve(__dirname, '..');
  const bytes = fs.readFileSync(path.join(directory, 'manifest.json'));
  const manifest = JSON.parse(bytes);
  assert.equal(manifest.qualifiedApplicationSha256, baselineSha256);
  const files = {};
  for (const [name, expected] of Object.entries(manifest.files)) {
    const file = fs.readFileSync(path.join(directory, name));
    assert.equal(sha256(file), expected, `reviewed retention source drift: ${name}`);
    files[name] = file;
  }
  return { manifest, manifestSha256: sha256(bytes), files };
}

async function applyCandidate(db, input = candidateSources()) {
  await execute(db, 'SET check_function_bodies=off;', 'interdependent definition load only');
  await execute(db, input.files['schema.sql'].toString('utf8'), 'NEED retention schema');
  await execute(db, input.files['reference-forward.sql'].toString('utf8'), 'exact declared closure reference successor');
  await execute(db, input.files['definitions.sql'].toString('utf8'), 'complete reviewed retention definitions/ACL/triggers');
  await execute(db, 'SET check_function_bodies=on;', 'restore body validation before any scenario');
  const declarations = [...input.manifest.changed.map(r => ({ ...r, bodyMd5: r.afterBodyMd5 })), ...input.manifest.added];
  const actual = (await db.query(`SELECT x.signature,md5(p.prosrc) AS body_md5,
    pg_get_userbyid(p.proowner) AS owner,p.proacl::text AS acl
    FROM jsonb_to_recordset($1) x(signature text) JOIN pg_proc p ON p.oid=to_regprocedure(x.signature)`,
  [JSON.stringify(declarations)])).rows;
  assert.equal(actual.length, declarations.length);
  for (const row of actual) {
    const expected = declarations.find(r => r.signature === row.signature);
    assert.equal(row.body_md5, expected.bodyMd5, row.signature);
    assert.equal(row.owner, expected.owner, row.signature);
    assert.equal(row.acl, expected.acl, row.signature);
  }
  return input;
}

async function database({ overlay = true } = {}) {
  const input = source();
  const db = new PGlite({ extensions: { pgcrypto } });
  try {
    await execute(db, platform, 'explicit PGlite platform');
    await execute(db, 'SET search_path=pg_catalog; SET check_function_bodies=off;', 'load settings');
    await execute(db, input.lines.find(s => s.startsWith('DO $r01_default_reset$')), 'exact default privilege reset');
    await execute(db, input.lines.filter(s => /^ALTER SCHEMA /.test(s)).join('\n'), 'exact application schema ownership');
    const prerequisite = input.functions.find(s => s.startsWith('CREATE OR REPLACE FUNCTION private.taxonomy_normalize_v1('));
    await execute(db, prerequisite, 'generated-column prerequisite');
    await execute(db, input.lines.filter(s => /^CREATE SEQUENCE /.test(s)).join('\n'), 'application sequences');
    let adaptedColumns = 0;
    for (const ddl of input.tables) {
      const local = ddl.replace(/extensions\.(geometry|geography)\((MultiPolygon|Point),4326\)/g, (_all, type) => {
        adaptedColumns++; return `extensions.${type}`;
      });
      await execute(db, local, ddl.split('\n')[0]);
    }
    assert.equal(adaptedColumns, 4, 'only four reviewed PostGIS columns are adapted');
    await execute(db, input.functions.join('\n'), 'all exact application function bodies');
    const tableAlters = input.lines.filter(s => /^ALTER TABLE /.test(s) && !/ (?:ENABLE|DISABLE) TRIGGER /.test(s));
    await execute(db, tableAlters.join('\n'), 'exact table defaults/constraints/ownership/RLS');
    await execute(db, input.lines.filter(s => /^ALTER SEQUENCE /.test(s)).join('\n'), 'exact sequence ownership');
    const indexes = input.lines.filter(s => /^CREATE (?:UNIQUE )?INDEX /.test(s));
    const skipped = [];
    await execute(db, indexes.filter(s => {
      const name = s.match(/^CREATE (?:UNIQUE )?INDEX (\w+)/)[1];
      if (!spatialIndexes.has(name)) return true;
      skipped.push(name); return false;
    }).join('\n'), 'exact nonspatial indexes');
    assert.deepEqual(new Set(skipped), spatialIndexes);
    await execute(db, input.lines.find(s => s.startsWith('DO $r01_acl_reset$')), 'exact source ACL reset before grants');
    const security = input.lines.filter(s => /^(?:ALTER FUNCTION |ALTER PROCEDURE |REVOKE |GRANT |CREATE (?:CONSTRAINT )?TRIGGER |CREATE POLICY )/.test(s));
    await execute(db, security.join('\n'), 'exact function ACLs/triggers/policies');
    await execute(db, input.lines.filter(s => /^ALTER TABLE .* (?:ENABLE|DISABLE) TRIGGER /.test(s)).join('\n'), 'exact trigger enabled states');
    await execute(db, 'SET check_function_bodies=on;', 'restore body validation');
    const expectedBodies = input.functions.map(s => {
      const name = s.match(/^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) ([^(]+)/)[1];
      const body = s.match(/\bAS (\$(?:function|procedure)\$)([\s\S]*?)\1/)[2];
      return `${name}:${crypto.createHash('md5').update(body).digest('hex')}`;
    }).sort();
    const actualBodies = (await db.query(`SELECT n.nspname||'.'||p.proname||':'||md5(p.prosrc) AS value
      FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
      WHERE n.nspname IN ('public','private','rls_private') ORDER BY 1`)).rows.map(r => r.value);
    assert.deepEqual(actualBodies, expectedBodies, 'all 771 application bodies remain exact; no business stubs');
    const baselineRoot = process.env.USKOCI_RETENTION_BASELINE_ROOT || root;
    const referenceBytes = fs.readFileSync(path.join(baselineRoot, 'scripts/lab/fresh-install-20261211/source/closure-dataset-catalog.json'));
    assert.equal(sha256(referenceBytes), 'f7d7300107421e0a47c98fbf2df11f7c110a0d9ad265bc890e0587a4f81171b4', 'qualified 126-reference catalog');
    const reference = JSON.parse(referenceBytes);
    await db.query(`INSERT INTO private.closure_dataset_catalog_v5(data_class,relations)
      SELECT data_class,relations FROM jsonb_populate_recordset(NULL::private.closure_dataset_catalog_v5,$1)`, [JSON.stringify(reference)]);
    const runtimeBytes = fs.readFileSync(path.join(baselineRoot, 'scripts/lab/fresh-install-20261211/source/runtime-reference.json'));
    assert.equal(sha256(runtimeBytes), 'ea6ceb879bcf0d2498f52e586060a60e5d5f27596339ff9d15856674b0c648a5', 'qualified typed fact registry source');
    const registry = JSON.parse(runtimeBytes).references.need_fact_registry;
    await db.query(`INSERT INTO private.need_fact_registry SELECT * FROM jsonb_populate_recordset(NULL::private.need_fact_registry,$1)`, [JSON.stringify(registry)]);
    if (overlay) await applyCandidate(db);
    return db;
  } catch (error) { await db.close(); throw error; }
}

module.exports = { database, applyCandidate, candidateSources, definition, source, statements, baselineSha256, relativeBaseline, sha256 };
