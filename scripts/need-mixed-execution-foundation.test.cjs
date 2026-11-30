'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const sql = readFileSync(join(__dirname, 'sql/need_mixed_execution_foundation_candidate.sql'), 'utf8');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;

// Minimal isolated schema matching the live column types and existing admission
// dependencies. This is not the full marketplace schema or a hosted DEV test.
async function schema(db) {
  await db.exec(`CREATE SCHEMA private; CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
    CREATE TABLE public.needs (id uuid PRIMARY KEY, execution_location_mode text NOT NULL, category_id uuid, revision integer NOT NULL DEFAULT 1);
    CREATE TABLE private.work_taxonomy_need_snapshots (need_id uuid, need_revision integer, category_id uuid,
      reviewed_by_requester boolean NOT NULL, classification_state text NOT NULL, PRIMARY KEY(need_id,need_revision));
    CREATE TABLE private.work_taxonomy_categories (id uuid PRIMARY KEY, state text NOT NULL);
    CREATE TABLE private.work_taxonomy_category_modes (category_id uuid, execution_scope text, PRIMARY KEY(category_id,execution_scope));
    CREATE TABLE private.worker_execution_mode_choices (worker_account_id uuid PRIMARY KEY, modes text[], confirmed_at timestamptz);
    CREATE TABLE private.work_taxonomy_worker_capabilities (worker_account_id uuid, category_id uuid, excluded boolean NOT NULL,
      PRIMARY KEY(worker_account_id,category_id));
    CREATE TABLE private.worker_ai_saves (account_id uuid, review_id uuid, client_request_id uuid, PRIMARY KEY(account_id,review_id,client_request_id));
    CREATE TABLE private.taxonomy_confirmed_worker_modes_v1 (worker_account_id uuid, category_id uuid, execution_scope text,
      source_review_id uuid, source_request_key uuid, active boolean NOT NULL, PRIMARY KEY(worker_account_id,category_id,execution_scope));`);
}

test('mixed execution is explicit and leaves legacy and transport tasks unchanged', async () => {
  const db = new PGlite();
  try {
    await schema(db);
    await db.exec(`INSERT INTO public.needs(id,execution_location_mode) VALUES
      ('${id(1)}','STATIONARY'),('${id(2)}','REMOTE'),('${id(3)}','POINT_TO_POINT'),('${id(4)}','AREA_BASED'),('${id(5)}','MULTI_STOP');`);
    await db.exec(sql);
    const before = await db.query(`SELECT id, accepts_remote,
      private.need_execution_scopes_v1(execution_location_mode, accepts_remote) AS scopes
      FROM public.needs ORDER BY id`);
    assert.deepEqual(before.rows.map(r => [r.id, r.accepts_remote, r.scopes]), [
      [id(1), false, ['ON_SITE']], [id(2), false, ['REMOTE']],
      [id(3), false, ['ON_SITE']], [id(4), false, ['ON_SITE']], [id(5), false, ['ON_SITE']],
    ]);
    await db.exec(`UPDATE public.needs SET accepts_remote = true WHERE id = '${id(1)}'`);
    assert.deepEqual((await db.query(`SELECT private.need_execution_scopes_v1(execution_location_mode, accepts_remote) AS scopes FROM public.needs WHERE id='${id(1)}'`)).rows[0].scopes, ['ON_SITE','REMOTE']);
    for (const n of [2,3,5]) await assert.rejects(db.exec(`UPDATE public.needs SET accepts_remote = true WHERE id = '${id(n)}'`), /needs_accepts_remote_mode_chk/);
    await db.exec(`UPDATE public.needs SET accepts_remote = true WHERE id = '${id(4)}'`);
    assert.deepEqual((await db.query(`SELECT private.need_execution_scopes_v1(execution_location_mode, accepts_remote) AS scopes FROM public.needs WHERE id='${id(4)}'`)).rows[0].scopes, ['ON_SITE','REMOTE']);
    for (const mode of ['REMOTE','STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED','UNKNOWN',null]) {
      assert.deepEqual((await db.query('SELECT private.need_execution_scopes_v1($1,NULL) scopes',[mode])).rows[0].scopes,[]);
    }
  } finally { await db.close(); }
});

test('mixed scope requires exact signed need revision, both catalog modes and saved worker consent for that same scope',async()=>{
  const db=new PGlite();
  try {
    await schema(db); await db.exec(sql);
    const need=id(1),cat=id(10),onSite=id(20),remote=id(21),both=id(22),unsigned=id(23);
    await db.exec(`INSERT INTO public.needs(id,execution_location_mode,category_id,accepts_remote) VALUES ('${need}','STATIONARY','${cat}',true);
      INSERT INTO private.work_taxonomy_categories VALUES ('${cat}','ESTABLISHED');
      INSERT INTO private.work_taxonomy_category_modes VALUES ('${cat}','ON_SITE'),('${cat}','REMOTE');
      INSERT INTO private.work_taxonomy_need_snapshots(need_id,need_revision,category_id,reviewed_by_requester,classification_state)
        VALUES ('${need}',1,'${cat}',true,'CONFIRMED');`);
    for(const [worker,modes] of [[onSite,['ON_SITE']],[remote,['REMOTE']],[both,['ON_SITE','REMOTE']],[unsigned,['REMOTE']]]) {
      await db.query('INSERT INTO private.worker_execution_mode_choices VALUES ($1,$2,now())',[worker,modes]);
      await db.query('INSERT INTO private.work_taxonomy_worker_capabilities VALUES ($1,$2,false)',[worker,cat]);
      if(worker!==unsigned) await db.query('INSERT INTO private.worker_ai_saves VALUES ($1,$2,$3)',[worker,id(40),id(41)]);
      for(const mode of modes) await db.query('INSERT INTO private.taxonomy_confirmed_worker_modes_v1 VALUES ($1,$2,$3,$4,$5,true)',[worker,cat,mode,id(40),id(41)]);
    }
    const eligible=async(worker,scope)=>(await db.query('SELECT private.taxonomy_scope_eligible_v1($1,$2,$3) allowed',[need,worker,scope])).rows[0].allowed;
    const pair=async worker=>[await eligible(worker,'ON_SITE'),await eligible(worker,'REMOTE')];
    assert.deepEqual(await pair(both),[false,false],'legacy snapshot cannot grant an additional mode');
    await db.exec(`UPDATE private.work_taxonomy_need_snapshots SET execution_scopes=ARRAY['ON_SITE','REMOTE']`);
    assert.deepEqual(await pair(onSite),[true,false]); assert.deepEqual(await pair(remote),[false,true]);
    assert.deepEqual(await pair(both),[true,true]); assert.deepEqual(await pair(unsigned),[false,false]);
    assert.equal(await eligible(both,'BOTH'),false); assert.equal(await eligible(both,null),false);
    await db.exec(`UPDATE private.worker_execution_mode_choices SET confirmed_at=NULL WHERE worker_account_id='${remote}'`);
    assert.deepEqual(await pair(remote),[false,false]);
    await db.exec(`UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=false WHERE worker_account_id='${both}' AND execution_scope='REMOTE'`);
    assert.deepEqual(await pair(both),[true,false]);
    await db.exec(`DELETE FROM private.work_taxonomy_category_modes WHERE execution_scope='REMOTE'`);
    assert.deepEqual(await pair(onSite),[false,false],'a signed dual option must have both catalog modes');
    await db.exec(`INSERT INTO private.work_taxonomy_category_modes VALUES ('${cat}','REMOTE'); UPDATE public.needs SET revision=2`);
    assert.deepEqual(await pair(onSite),[false,false],'stale signed revision');
    await db.exec(`UPDATE public.needs SET revision=1,accepts_remote=false`);
    assert.deepEqual(await pair(onSite),[false,false],'mutable task flags cannot overrule the signed mode set');
    await db.exec(`UPDATE private.work_taxonomy_need_snapshots SET execution_scopes=NULL`);
    assert.deepEqual(await pair(onSite),[true,false],'legacy single-mode consent is retained');
  } finally { await db.close(); }
});

test('candidate rejects invalid signed scope sets and grants no direct helper access',async()=>{
  const db=new PGlite();
  try {
    await schema(db); await db.exec(sql);
    await db.exec(`INSERT INTO private.work_taxonomy_need_snapshots(need_id,need_revision,category_id,reviewed_by_requester,classification_state)
      VALUES ('${id(1)}',1,'${id(10)}',true,'CONFIRMED')`);
    for(const scopes of [[],['REMOTE','ON_SITE'],['ON_SITE','ON_SITE'],['BOTH'],['ON_SITE',null]]) {
      await assert.rejects(db.query('UPDATE private.work_taxonomy_need_snapshots SET execution_scopes=$1',[scopes]),/need_snapshot_execution_scopes_chk/);
    }
    for(const role of ['anon','authenticated','service_role']) for(const signature of ['private.need_execution_scopes_v1(text,boolean)','private.taxonomy_scope_eligible_v1(uuid,uuid,text)']) {
      assert.equal((await db.query("SELECT has_function_privilege($1,$2,'EXECUTE') allowed",[role,signature])).rows[0].allowed,false);
    }
  } finally { await db.close(); }
});

test('candidate rejects a nullable legacy topology before any schema change',async()=>{
  const db=new PGlite();
  try {
    await schema(db); await db.exec('ALTER TABLE public.needs ALTER COLUMN execution_location_mode DROP NOT NULL');
    await assert.rejects(db.exec(sql),/NEED_MIXED_EXECUTION_PREIMAGE_DRIFT/);
  } finally { await db.close(); }
});
