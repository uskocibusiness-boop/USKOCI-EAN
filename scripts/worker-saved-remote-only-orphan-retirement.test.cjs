'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const current=path.join(__dirname,'../supabase/schema/current');
const manifest=JSON.parse(fs.readFileSync(path.join(current,'manifest.json'),'utf8'));
const entry=manifest.entries.find(item=>item.schema==='private'&&item.name==='worker_saved_remote_only_v1');
const source=fs.readFileSync(path.join(current,entry.file),'utf8');
const candidate=fs.readFileSync(path.join(__dirname,'sql/worker_saved_remote_only_orphan_retirement_20261211.candidate.sql'),'utf8');
const rollback=fs.readFileSync(path.join(__dirname,'sql/worker_saved_remote_only_orphan_retirement_20261211.rollback.sql'),'utf8');
const signature='private.worker_saved_remote_only_v1(uuid)';
const unfenced=sql=>sql.replace(/DO \$source_only\$ BEGIN[\s\S]*?END \$source_only\$;/,'');
const filesUnder=dir=>fs.readdirSync(dir,{withFileTypes:true}).flatMap(item=>
 item.isDirectory()?filesUnder(path.join(dir,item.name)):[path.join(dir,item.name)]);
async function state(db){return (await db.query(`SELECT md5(pg_get_functiondef(p.oid)) md5,p.proacl::text acl,
 p.proowner::regrole::text owner FROM pg_proc p WHERE p.oid=to_regprocedure($1)`,[signature])).rows[0]??null;}
async function fixture(){
 const db=new PGlite();
 await db.exec(`CREATE SCHEMA private;CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role;
  SET check_function_bodies=off;`);
 await db.exec(source);
 await db.exec(`REVOKE ALL ON FUNCTION ${signature} FROM PUBLIC,anon,authenticated,service_role,postgres;
  GRANT EXECUTE ON FUNCTION ${signature} TO postgres;`);
 return db;
}

test('captured private helper is uncalled in current routines, active source and runtime jobs',()=>{
 assert.ok(entry);assert.equal(entry.aclRaw,'{postgres=X/postgres}');
 const other=manifest.entries.filter(item=>item.file!==entry.file).filter(item=>
  fs.readFileSync(path.join(current,item.file),'utf8').includes('worker_saved_remote_only_v1'));
 assert.deepEqual(other.map(item=>item.identity),[]);
 const root=path.join(__dirname,'..');
 assert.doesNotMatch(fs.readFileSync(path.join(current,'runtime-metadata.json'),'utf8'),/worker_saved_remote_only_v1/);
 const activeFiles=[...filesUnder(path.join(root,'src')),...filesUnder(path.join(root,'supabase/functions'))]
  .filter(file=>/\.(ts|tsx|js|mjs)$/.test(file));
 assert.deepEqual(activeFiles.filter(file=>fs.readFileSync(file,'utf8').includes('worker_saved_remote_only_v1')),[]);
 assert.equal(rollback.slice(rollback.indexOf('CREATE OR REPLACE FUNCTION'),rollback.indexOf('$function$;')+'$function$;'.length).replace(/\r/g,''),
  source.trim().replace(/\r/g,'')+';');
});

test('retirement rejects unsafe execution and restores the exact private preimage twice',async()=>{
 const db=await fixture();try{
  const before=await state(db);assert.deepEqual(before,{md5:entry.md5,acl:entry.aclRaw,owner:entry.owner});
  await assert.rejects(db.exec(candidate),/WORKER_SAVED_REMOTE_ONLY_RETIREMENT_SOURCE_ONLY/);
  await assert.rejects(db.exec(rollback),/WORKER_SAVED_REMOTE_ONLY_ROLLBACK_SOURCE_ONLY/);
  assert.deepEqual(await state(db),before);

  await db.exec(`CREATE OR REPLACE FUNCTION private.worker_saved_remote_only_v1(aid uuid) RETURNS boolean LANGUAGE sql AS $$SELECT false$$`);
  await assert.rejects(db.exec(unfenced(candidate)),/WORKER_SAVED_REMOTE_ONLY_PREIMAGE_MISMATCH/);
  await db.exec('ROLLBACK');await db.exec(source);
  await db.exec(`GRANT EXECUTE ON FUNCTION ${signature} TO authenticated`);
  await assert.rejects(db.exec(unfenced(candidate)),/WORKER_SAVED_REMOTE_ONLY_PREIMAGE_MISMATCH/);
  await db.exec('ROLLBACK');await db.exec(`REVOKE ALL ON FUNCTION ${signature} FROM authenticated`);

  await db.exec(`CREATE FUNCTION private.late_remote_caller() RETURNS boolean LANGUAGE plpgsql AS $$
    BEGIN RETURN private.worker_saved_remote_only_v1(NULL::uuid); END $$`);
  await assert.rejects(db.exec(unfenced(candidate)),/WORKER_SAVED_REMOTE_ONLY_CALLER_PRESENT/);
  await db.exec('ROLLBACK');await db.exec('DROP FUNCTION private.late_remote_caller()');

  await db.exec(`CREATE SCHEMA cron;CREATE TABLE cron.job(command text);
    INSERT INTO cron.job VALUES ('select private.worker_saved_remote_only_v1(null)')`);
  await assert.rejects(db.exec(unfenced(candidate)),/WORKER_SAVED_REMOTE_ONLY_CRON_CALLER/);
  await db.exec('ROLLBACK');await db.exec('DELETE FROM cron.job');

  await db.exec(`CREATE VIEW private.late_remote_view AS SELECT private.worker_saved_remote_only_v1(NULL::uuid) AS remote_only`);
  await assert.rejects(db.exec(unfenced(candidate)),/other objects depend on it/);
  await db.exec('ROLLBACK');await db.exec('DROP VIEW private.late_remote_view');
  assert.deepEqual(await state(db),before);

  for(let pass=0;pass<2;pass++){
   await db.exec(unfenced(candidate));assert.equal(await state(db),null);
   await db.exec(unfenced(rollback));assert.deepEqual(await state(db),before);
  }
 }finally{await db.close();}
});
