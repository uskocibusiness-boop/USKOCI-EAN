'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const here=__dirname;
const sql=name=>fs.readFileSync(path.join(here,name),'utf8')
  .replace(/DO \$preflight\$[\s\S]*?END \$preflight\$;/,'')
  .replace(/DO \$postflight\$[\s\S]*?END \$postflight\$;/,'');

test('captured empty schema survives forward, rollback and fresh-overlay roundtrip',async()=>{
 const db=new PGlite();
 try{
  await db.exec(`
   CREATE SCHEMA private;
   CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
   CREATE TABLE private.work_taxonomy_categories(id uuid PRIMARY KEY,parent_id uuid,state text);
   CREATE TABLE private.work_taxonomy_category_modes(category_id uuid,execution_scope text);
   CREATE OR REPLACE FUNCTION private.taxonomy_normalize_v1(x text) RETURNS text LANGUAGE sql IMMUTABLE AS $$ SELECT lower(x) $$;
   SET check_function_bodies=off;
  `);
  await db.exec(sql('rollback.sql'));
  assert.equal((await db.query("select count(*)::int n from pg_class where relnamespace='private'::regnamespace and relname ~ '^work_taxonomy_(legacy_kind_map|risk_actions|sentence_prefixes|service_meanings|service_scopes|service_verbs|standard_coverage)$'")).rows[0].n,7);
  await db.exec(sql('forward.sql'));
  assert.equal((await db.query("select count(*)::int n from pg_class where relnamespace='private'::regnamespace and relname ~ '^work_taxonomy_(legacy_kind_map|risk_actions|sentence_prefixes|service_meanings|service_scopes|service_verbs|standard_coverage)$'")).rows[0].n,0);
  await db.exec(sql('rollback.sql'));
  assert.equal((await db.query("select count(*)::int n from pg_class where relnamespace='private'::regnamespace and relname ~ '^work_taxonomy_(legacy_kind_map|risk_actions|sentence_prefixes|service_meanings|service_scopes|service_verbs|standard_coverage)$'")).rows[0].n,7);
  await db.exec(sql('fresh-overlay.sql'));
  assert.equal((await db.query("select count(*)::int n from pg_class where relnamespace='private'::regnamespace and relname ~ '^work_taxonomy_(legacy_kind_map|risk_actions|sentence_prefixes|service_meanings|service_scopes|service_verbs|standard_coverage)$'")).rows[0].n,0);
  assert.notEqual((await db.query("select to_regclass('private.work_taxonomy_categories') value")).rows[0].value,null);
 }finally{await db.close()}
});
