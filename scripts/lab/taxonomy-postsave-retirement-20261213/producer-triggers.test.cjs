'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');

const read=name=>fs.readFileSync(path.join(__dirname,name),'utf8');
const ddl=sql=>sql.replace(/DO \$preflight\$[\s\S]*?END \$preflight\$;/,'')
  .replace(/DO \$postflight\$[\s\S]*?END \$postflight\$;/,'');
const forward=read('producer-triggers-forward.sql');
const rollback=read('producer-triggers-rollback.sql');

test('SQL-014 partial change only drops and recreates the two producer triggers',async()=>{
 assert.deepEqual([...forward.matchAll(/^DROP TRIGGER (\w+) ON private\.(\w+);$/gm)].map(x=>[x[1],x[2]]),[
  ['taxonomy_enqueue_need_accepted_v1','ai_task_review_commands'],
  ['taxonomy_enqueue_worker_saved_v1','worker_ai_saves'],
 ]);
 assert.equal((rollback.match(/^CREATE TRIGGER /gm)||[]).length,2);
 assert.doesNotMatch(forward,/\b(?:DROP TABLE|DROP FUNCTION|DELETE FROM|TRUNCATE|CASCADE)\b/i);
 assert.doesNotMatch(rollback,/\b(?:DROP TABLE|DROP FUNCTION|DELETE FROM|TRUNCATE|CASCADE)\b/i);
 const db=new PGlite();
 try{
  await db.exec(`CREATE SCHEMA private;
   CREATE TABLE private.ai_task_review_commands(id integer);
   CREATE TABLE private.worker_ai_saves(id integer);
   CREATE FUNCTION private.taxonomy_queue_review_after_save_v1() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RETURN NEW; END $$;
   CREATE TRIGGER taxonomy_enqueue_need_accepted_v1 AFTER INSERT ON private.ai_task_review_commands FOR EACH ROW EXECUTE FUNCTION private.taxonomy_queue_review_after_save_v1();
   CREATE TRIGGER taxonomy_enqueue_worker_saved_v1 AFTER INSERT ON private.worker_ai_saves FOR EACH ROW EXECUTE FUNCTION private.taxonomy_queue_review_after_save_v1();`);
  const count=async()=>(await db.query("SELECT count(*)::int n FROM pg_trigger WHERE tgname IN ('taxonomy_enqueue_need_accepted_v1','taxonomy_enqueue_worker_saved_v1')")).rows[0].n;
  assert.equal(await count(),2);
  await db.exec(ddl(forward));
  assert.equal(await count(),0);
  await db.exec(ddl(rollback));
  assert.equal(await count(),2);
 }finally{await db.close()}
});
