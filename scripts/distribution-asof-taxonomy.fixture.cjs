'use strict';
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const legacy=require('./distribution-batch-taxonomy.fixture.cjs');
const {fixture:originalFixture,id,NEED,CHILD,BROAD}=legacy;
const {inventory,base}=require('./distribution-asof-sources.fixture.cjs');
const catalog=JSON.parse(fs.readFileSync(path.join(__dirname,'../supabase/schema/current/r10-digest-structure-preimage-20261211.json'),'utf8')).schemaTables;
const read=name=>fs.readFileSync(path.join(base,name),'utf8');
const accounts=[id(10),id(20),id(30)],kinds=[1,3,5,6,7,8,9];
async function fixture(){
 const db=await originalFixture();
 try{
  for(const s of inventory){
   const actual=catalog.find(t=>t.table===s.relation),wanted=new Set([...s.key,...s.projected_fields.map(f=>f.split('.')[0].split('[')[0])]);
   const columns=actual.columns.filter(c=>wanted.has(c[0]));
   if(!(await db.query('SELECT to_regclass($1) value',[s.relation])).rows[0].value){
    await db.exec(`CREATE TABLE ${s.relation}(${columns.map(([name,type])=>name+' '+type).join(',')},PRIMARY KEY(${s.key.join(',')}));`);
   }else{
    const present=(await db.query('SELECT attname FROM pg_attribute WHERE attrelid=$1::regclass AND attnum>0 AND NOT attisdropped',[s.relation])).rows.map(r=>r.attname);
    for(const [name,type] of columns)if(!present.includes(name))await db.exec(`ALTER TABLE ${s.relation} ADD COLUMN ${name} ${type}`);
   }
  }
  await db.exec(`CREATE FUNCTION private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb) RETURNS boolean
   LANGUAGE sql STABLE AS $$ SELECT false $$;`);
  await db.exec(read('asof-sources.sql'));await db.exec(read('asof-source-triggers.sql'));
  await db.query('SELECT private.dispatch_match_fact_backfill_v1()');
  await db.exec(read('asof-taxonomy.sql'));
  await db.exec(`CREATE TABLE private.fixture_publications(name text PRIMARY KEY,task jsonb,
   snapshot pg_snapshot NOT NULL DEFAULT pg_current_snapshot(),publisher xid8 NOT NULL DEFAULT pg_current_xact_id(),
   barrier bigint NOT NULL DEFAULT nextval('private.dispatch_match_fact_order_v1'));`);
  await db.query("INSERT INTO private.fixture_publications(name,task) VALUES('original',private.taxonomy_need_inputs_v3($1,NULL))",[NEED]);
  return db;
 }catch(error){await db.close();throw error;}
}
async function historical(db,scope){
 return(await db.query(`WITH publication AS(SELECT * FROM private.fixture_publications WHERE name='original'),
 sources AS(SELECT k::text kind,coalesce(jsonb_agg(f.value) FILTER(WHERE f.value IS NOT NULL),'[]'::jsonb) values
  FROM publication p CROSS JOIN unnest($1::smallint[]) k
  LEFT JOIN LATERAL private.dispatch_match_fact_rows_v1(k,p.snapshot,p.publisher,p.barrier,$2::uuid[],NULL) f(value) ON true GROUP BY k),
 inputs AS(SELECT jsonb_object_agg(kind,values) value FROM sources)
 SELECT a.account_id,coalesce(f.tier,'NO_SAFE_MATCH') tier FROM unnest($2::uuid[]) a(account_id)
 CROSS JOIN publication p CROSS JOIN inputs i LEFT JOIN private.taxonomy_scope_fit_facts_v3(p.task,i.value,$3) f
 ON f.worker_account_id=a.account_id ORDER BY a.account_id`,[kinds,accounts,scope])).rows.map(r=>r.tier);
}


module.exports={fixture,historical,id,NEED,CHILD,BROAD,accounts,kinds,read,inventory,base};
