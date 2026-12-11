'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const candidate = fs.readFileSync(
  path.join(__dirname, 'sql/taxonomy_risk_triage_semantic_cleanup_20261210.candidate.sql'),
  'utf8',
);
assert.match(candidate, /TAXONOMY_TRIAGE_SOURCE_ONLY_INTEGRATED_V2_REQUIRED/);
assert.match(candidate, /V2_CAPTURE_PREIMAGE_MISMATCH/);
assert.match(candidate, /V2_CAPTURE_VALIDATOR_PREIMAGE_MISMATCH/);
const start = candidate.indexOf('CREATE OR REPLACE FUNCTION');
const end = candidate.indexOf('$function$;', start);
assert.ok(start >= 0 && end > start, 'complete function definition is present');
const definition = candidate.slice(start, end + '$function$;'.length);
const validatorStart = candidate.indexOf('CREATE OR REPLACE FUNCTION private.taxonomy_validate_capture_v2(');
const validatorEnd = candidate.indexOf('$function$;', validatorStart);
assert.ok(validatorStart > end && validatorEnd > validatorStart, 'complete V2 validator definition is present');
const validatorDefinition = candidate.slice(validatorStart, validatorEnd + '$function$;'.length);
assert.doesNotMatch(validatorDefinition, /v_key\s*=\s*'ostalo'/);
const applyStart = candidate.indexOf('CREATE OR REPLACE FUNCTION private.taxonomy_apply_reviewed_capture_v2(');
const applyEnd = candidate.indexOf('$function$;', applyStart);
assert.ok(applyStart > validatorEnd && applyEnd > applyStart, 'complete V2 writer definition is present');
const applyDefinition = candidate.slice(applyStart, applyEnd + '$function$;'.length);
const root = path.join(__dirname, '..');
const current = name => fs.readFileSync(path.join(root, 'supabase/schema/current', name), 'utf8') + ';';
const currentFunction = prefix => {
  const names = fs.readdirSync(path.join(root, 'supabase/schema/current'));
  const name = names.find(file => file.startsWith(`${prefix}__`) && file.endsWith('.sql'));
  assert.ok(name, `current SQL snapshot exists for ${prefix}`);
  return current(name);
};
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const rootId = id(1), fingerprint = 'a'.repeat(64);

test('source-only fence and exact current SQL preimages guard the coordinated package', async () => {
  const db = new PGlite();
  try {
    await db.exec('CREATE SCHEMA private; CREATE ROLE service_role;');
    for (const name of [
      'private.taxonomy_risk_triage_v1',
      'private.taxonomy_validate_capture_v2',
      'private.taxonomy_apply_reviewed_capture_v2',
      'private.taxonomy_catalog_snapshot_v2',
    ]) await db.exec(currentFunction(name));
    await db.exec(`REVOKE ALL ON FUNCTION private.taxonomy_catalog_snapshot_v2() FROM PUBLIC;
      GRANT EXECUTE ON FUNCTION private.taxonomy_catalog_snapshot_v2() TO postgres, service_role;`);
    await assert.rejects(db.exec(candidate), /TAXONOMY_TRIAGE_SOURCE_ONLY_INTEGRATED_V2_REQUIRED/);
    const packageWithoutFence = candidate.replace(
      /DO \$source_only\$ BEGIN RAISE EXCEPTION '[^']+'; END \$source_only\$;/,
      '',
    );
    assert.notEqual(packageWithoutFence, candidate, 'test removed the source-only fence');
    await db.exec('BEGIN; GRANT EXECUTE ON FUNCTION private.taxonomy_catalog_snapshot_v2() TO PUBLIC;');
    await assert.rejects(db.exec(packageWithoutFence), /V2_CATALOG_SNAPSHOT_PREIMAGE_MISMATCH/);
    await db.exec('ROLLBACK;');
    assert.match((await db.query("SELECT pg_get_functiondef('private.taxonomy_risk_triage_v1(text)'::regprocedure) body")).rows[0].body,
      /ostalo\|drugo\|razno\|sve\|svasta/, 'preflight drift leaves all earlier definitions unchanged');
    await db.exec(packageWithoutFence);
    const bodies = await db.query(`SELECT
      pg_get_functiondef('private.taxonomy_risk_triage_v1(text)'::regprocedure) triage,
      pg_get_functiondef('private.taxonomy_validate_capture_v2(jsonb,text,jsonb)'::regprocedure) validator,
      pg_get_functiondef('private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)'::regprocedure) writer`);
    assert.doesNotMatch(bodies.rows[0].triage, /ostalo\|drugo\|razno\|sve\|svasta/);
    assert.doesNotMatch(bodies.rows[0].validator, /v_key\s*=\s*'ostalo'/);
    assert.doesNotMatch(bodies.rows[0].writer, /taxonomy_risk_triage_v1/);
    await assert.rejects(db.exec(packageWithoutFence), /RISK_TRIAGE_PREIMAGE_MISMATCH/);
  } finally { await db.close(); }
});

test('previous deployed body reproduces the lexical veto', async () => {
  const previous = fs.readFileSync(
    path.join(__dirname, 'sql/risk_triage_semantic_list_20261209.sql'),
    'utf8',
  );
  const oldStart = previous.indexOf('CREATE OR REPLACE FUNCTION');
  const oldEnd = previous.indexOf('$function$;', oldStart);
  const db = new PGlite();
  try {
    await db.exec(`
      CREATE SCHEMA private;
      CREATE FUNCTION private.taxonomy_normalize_v1(t text)
      RETURNS text LANGUAGE sql IMMUTABLE
      AS 'select lower(translate(btrim(t),''ŠĐČĆŽšđčćž'',''SDCCZsdccz''))';
      CREATE TABLE private.work_taxonomy_risk_rules(
        pattern text, decision text, enabled boolean
      );
    `);
    await db.exec(previous.slice(oldStart, oldEnd + '$function$;'.length));
    const result = await db.query(
      'select private.taxonomy_risk_triage_v1($1) as decision',
      ['Popravljam sve vrste bicikala'],
    );
    assert.equal(result.rows[0].decision, 'NEEDS_CLARIFICATION');
  } finally {
    await db.close();
  }
});

test('technical and safety triage does not classify Serbian capability wording', async () => {
  const db = new PGlite();
  try {
    await db.exec(`
      CREATE SCHEMA private;
      CREATE FUNCTION private.taxonomy_normalize_v1(t text)
      RETURNS text LANGUAGE sql IMMUTABLE
      AS 'select lower(translate(btrim(t),''ŠĐČĆŽšđčćž'',''SDCCZsdccz''))';
      CREATE TABLE private.work_taxonomy_risk_rules(
        pattern text, decision text, enabled boolean
      );
      INSERT INTO private.work_taxonomy_risk_rules VALUES
        ('oruzj', 'BLOCKED', true),
        ('lekov', 'REVIEW_REQUIRED', true);
    `);
    await db.exec(definition);
    const check = async label => (await db.query(
      'select private.taxonomy_risk_triage_v1($1) as decision',
      [label],
    )).rows[0].decision;

    for (const label of [
      'Popravljam sve vrste bicikala',
      'Servis svih vrsta bicikala',
      'Sastavljanje nameštaja',
      'Ostalo',
    ]) {
      assert.equal(await check(label), 'LOW_RISK_CANDIDATE', label);
    }
    assert.equal(await check('Prodaja oružja'), 'BLOCKED');
    assert.equal(await check('Dostava lekova'), 'REVIEW_REQUIRED');
    assert.equal(await check('ab'), 'NEEDS_CLARIFICATION');
    assert.equal(await check('<x>'), 'NEEDS_CLARIFICATION');
  } finally {
    await db.close();
  }
});

test('V2 signed capture admits reviewed Need and Worker labels without lexical veto, while policy and structure remain atomic', async () => {
  const db = new PGlite();
  try {
    await db.exec(`create schema private;
      create table private.work_taxonomy_control(singleton boolean primary key,catalog_version bigint,updated_at timestamptz);
      insert into private.work_taxonomy_control values(true,1,now());
      create table private.work_taxonomy_categories(id uuid primary key default gen_random_uuid(),canonical_key text unique,
        label text,parent_id uuid,state text,source text,catalog_version bigint,node_kind text);
      insert into private.work_taxonomy_categories(id,canonical_key,label,state,catalog_version,node_kind)
        values('${rootId}','root','Root','ESTABLISHED',1,'ROOT');
      create table private.work_taxonomy_category_modes(category_id uuid,execution_scope text,source_ref text);
      create table private.work_taxonomy_aliases(normalized_key text);
      create table private.work_taxonomy_audit(action text,category_id uuid,normalized_key text,catalog_version bigint,source_ref text);
      create table private.work_taxonomy_risk_rules(pattern text,decision text,enabled boolean);
      insert into private.work_taxonomy_risk_rules values('oruzj','BLOCKED',true),('lekov','REVIEW_REQUIRED',true),('bicikl','BLOCKED',false);
      create function private.taxonomy_lock_bound_catalog_v2(p_version bigint,p_fingerprint text)
        returns jsonb language plpgsql as $$
        declare current_version bigint;
        begin
          select catalog_version into current_version from private.work_taxonomy_control where singleton for update;
          if p_version is distinct from current_version or p_fingerprint is distinct from '${fingerprint}' then
            raise exception 'CATALOG_CHANGED';
          end if;
          return jsonb_build_object('snapshot',jsonb_build_object('nodes',jsonb_build_array(
            jsonb_build_object('id','${rootId}','kind','ROOT','modes','[]'::jsonb))));
        end$$;
      create function private.taxonomy_catalog_snapshot_v2() returns jsonb language sql stable as $$
        select jsonb_build_object('snapshot',jsonb_build_object('version',catalog_version),
          'catalogFingerprint','${fingerprint}') from private.work_taxonomy_control where singleton$$;
    `);
    const snapshotFiles = fs.readdirSync(path.join(root, 'supabase/schema/current'));
    const normalizeName = snapshotFiles.find(f => f.startsWith('private.taxonomy_normalize_v1__'));
    assert.ok(normalizeName);
    await db.exec(current(normalizeName));
    await db.exec(validatorDefinition);
    await db.exec(applyDefinition);
    assert.equal((await db.query("SELECT to_regprocedure('private.taxonomy_risk_triage_v1(text)') IS NULL absent")).rows[0].absent,
      true, 'V2 capture does not require the legacy lexical triage function');
    const version = async () => (await db.query('select catalog_version from private.work_taxonomy_control')).rows[0].catalog_version;
    const make = async (purpose, labels) => {
      const currentVersion = await version();
      const proposals = labels.map(label => ({schema:'CATALOG_PROPOSAL_V2',version:currentVersion,catalogFingerprint:fingerprint,
        action:'CREATE_NEW_BRANCH',service:label,mode:'ON_SITE',parentId:rootId,
        path:[{kind:'SERVICE',label,modes:['ON_SITE']}]}));
      return [JSON.stringify({schema:'CATALOG_CAPTURE_V2',purpose,catalogVersion:currentVersion,
        catalogFingerprint:fingerprint,proposals}),JSON.stringify(labels.map(service => ({service,mode:'ON_SITE'})))];
    };
    const apply = async (purpose,labels) => {
      const [capture,slots] = await make(purpose,labels);
      return (await db.query('select private.taxonomy_apply_reviewed_capture_v2($1::jsonb,$2,$3::jsonb,$4) result',
        [capture,purpose,slots,id(10)])).rows[0].result;
    };
    const count = async () => (await db.query("select count(*)::int n from private.work_taxonomy_categories where node_kind='SERVICE'")).rows[0].n;
    assert.equal((await apply('NEED_SERVICE',['Popravljam sve vrste bicikala'])).createdCount,1);
    assert.equal((await apply('WORKER_CAPABILITY',['Sastavljanje svih vrsta namestaja'])).createdCount,1);
    assert.equal(await count(),2);
    assert.equal(await version(),3);
    await assert.rejects(apply('WORKER_CAPABILITY',['Popravka satova','Prodaja oruzja']),/CATALOG_V2_SAFETY_REVIEW_REQUIRED/);
    await assert.rejects(apply('NEED_SERVICE',['Dostava lekova']),/CATALOG_V2_SAFETY_REVIEW_REQUIRED/);
    assert.equal((await apply('NEED_SERVICE',['Ostalo'])).createdCount,1);
    await assert.rejects(apply('NEED_SERVICE',['<x>']),/CATALOG_V2_SAFETY_REVIEW_REQUIRED/);
    const [unknownCapture,unknownSlots] = await make('NEED_SERVICE',['Popravka čamaca']);
    const unknown = JSON.parse(unknownCapture);
    unknown.proposals[0] = {schema:'CATALOG_PROPOSAL_V2',version:unknown.catalogVersion,catalogFingerprint:fingerprint,
      action:'REUSE_EXISTING',service:'Popravka čamaca',mode:'ON_SITE',categoryId:id(99)};
    await assert.rejects(db.query('select private.taxonomy_apply_reviewed_capture_v2($1::jsonb,$2,$3::jsonb,$4)',
      [JSON.stringify(unknown),'NEED_SERVICE',unknownSlots,id(11)]),/CATALOG_V2_SERVICE_MODE_INVALID/);
    const stale = JSON.parse(unknownCapture);
    stale.catalogVersion -= 1;
    stale.proposals[0].version -= 1;
    await assert.rejects(db.query('select private.taxonomy_apply_reviewed_capture_v2($1::jsonb,$2,$3::jsonb,$4)',
      [JSON.stringify(stale),'NEED_SERVICE',unknownSlots,id(12)]),/CATALOG_CHANGED/);
    const wrongMode = JSON.parse(unknownCapture);
    wrongMode.proposals[0].mode = 'REMOTE';
    await assert.rejects(db.query('select private.taxonomy_apply_reviewed_capture_v2($1::jsonb,$2,$3::jsonb,$4)',
      [JSON.stringify(wrongMode),'NEED_SERVICE',unknownSlots,id(13)]),/CATALOG_V2_SLOTS_INVALID/);
    assert.equal(await count(),3,'policy rejection does not write the first path of a batch');
    assert.equal(await version(),4,'policy rejection does not advance the catalog version');
  } finally { await db.close(); }
});
