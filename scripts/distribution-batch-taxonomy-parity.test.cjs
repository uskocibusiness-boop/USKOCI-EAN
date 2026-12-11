'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {fixture,id,NEED,OWNER,BROAD,CHILD,SIBLING,source,base}=require('./distribution-batch-taxonomy.fixture.cjs');
async function verify(db,expected,label){
 for(const scope of ['ON_SITE','REMOTE']){
  const actual=await db.query(`SELECT p.account_id,
   private.taxonomy_scope_fit_before_m02($1,p.account_id,$2) old_tier,
   private.taxonomy_scope_fit_v2($1,p.account_id,$2) scalar_tier,
   coalesce(b.tier,'NO_SAFE_MATCH') batch_tier
   FROM public.app_profiles p LEFT JOIN private.taxonomy_scope_fit_batch_v2($1,NULL,$2) b ON b.worker_account_id=p.account_id ORDER BY p.account_id`,[NEED,scope]);
  for(const row of actual.rows){assert.equal(row.scalar_tier,row.old_tier,`${label}/${scope} scalar`);assert.equal(row.batch_tier,row.old_tier,`${label}/${scope} batch`);}
  if(expected)assert.deepEqual(actual.rows.map(r=>r.batch_tier),typeof expected==='function'?expected(scope):expected,`${label}/${scope} independent expected set`);
 }
}

test('shared batch taxonomy preserves exact/inherited/sibling and every provenance refusal for all accounts together',async()=>{
 const db=await fixture();
 try{
  const admitted=['EXACT','INHERITED_STANDARD','NO_SAFE_MATCH'];const refused=['NO_SAFE_MATCH','NO_SAFE_MATCH','NO_SAFE_MATCH'];
  await verify(db,admitted,'admitted original');
  const cases=[
   ["UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=false",refused,'inactive modes'],
   ["UPDATE private.work_taxonomy_worker_capabilities SET updated_at=confirmed_at+interval '1 second'",refused,'edited unconfirmed capability'],
   ["UPDATE private.work_taxonomy_worker_capabilities SET origin='OTHER'",refused,'wrong origin'],
   ["UPDATE private.work_taxonomy_worker_capabilities SET confirmed_at=confirmed_at-interval '1 second'",refused,'confirmation timestamp mismatch'],
   ["UPDATE private.worker_ai_saves SET receipt=jsonb_set(receipt,'{authoritative}','false')",refused,'untrusted receipt'],
   ["UPDATE private.worker_ai_saves SET receipt=jsonb_set(receipt,'{profileStatus}','\"DRAFT\"')",refused,'inactive saved receipt'],
   [`UPDATE private.worker_ai_saves SET receipt=jsonb_set(receipt,'{profileId}',to_jsonb('${id(999)}'::text))`,refused,'wrong saved profile'],
   ["UPDATE private.worker_ai_saves SET created_at='2026-12-03'",refused,'save after binding'],
   ["UPDATE private.work_taxonomy_review_batches_v1 SET purpose='NEED_SERVICE'",refused,'wrong purpose'],
   ["UPDATE private.work_taxonomy_review_batches_v1 SET result=jsonb_set(result,'{status}','\"DRAFT\"')",refused,'uncommitted batch'],
   ["UPDATE private.work_taxonomy_review_batches_v1 SET result=jsonb_set(result,'{items}','[]')",refused,'unsigned item'],
   ["UPDATE private.work_taxonomy_worker_bindings_v1 SET catalog_version=2",refused,'catalog mismatch'],
   ["UPDATE private.work_taxonomy_worker_bindings_v1 SET bound_at='2026-12-04'",refused,'binding timestamp mismatch'],
   ["UPDATE public.app_profiles SET profile_status='DRAFT'",refused,'current draft'],
   ["UPDATE private.worker_execution_mode_choices SET consent_source='AUTOMATIC'",refused,'missing explicit consent'],
   ["UPDATE private.worker_execution_mode_choices SET modes=ARRAY['REMOTE']",scope=>scope==='REMOTE'?admitted:refused,'scope opt-in'],
   ["UPDATE private.worker_execution_mode_choices SET confirmed_at='2026-12-04'",refused,'mode confirmation mismatch'],
   ["UPDATE private.fixture_admission SET admitted=false",refused,'unadmitted need'],
   ["UPDATE private.fixture_path SET mode_supported=false",refused,'unsupported path'],
   ["UPDATE public.need_requirement_details SET handoff=NULL",scope=>scope==='REMOTE'?refused:admitted,'no remote handoff'],
   ["UPDATE private.taxonomy_confirmed_worker_modes_v1 SET handoff='{\"required\":true}' WHERE execution_scope='REMOTE'",scope=>scope==='REMOTE'?refused:admitted,'changed remote consent'],
   [`INSERT INTO private.work_taxonomy_worker_capabilities VALUES('${id(20)}','${CHILD}','2026-12-02',true,'WORKER_CONFIRMED','2026-12-02')`,['EXACT','NO_SAFE_MATCH','NO_SAFE_MATCH'],'directional descendant exclusion'],
   [`UPDATE public.needs SET requester_account_id='${id(10)}'`,['NO_SAFE_MATCH','INHERITED_STANDARD','NO_SAFE_MATCH'],'own need'],
   ["UPDATE public.needs SET execution_location_mode='REMOTE'",scope=>scope==='REMOTE'?admitted:refused,'remote has no local scope'],
   ["UPDATE public.needs SET execution_location_mode='UNKNOWN'",refused,'unknown execution'],
   ["UPDATE public.needs SET revision=NULL",refused,'missing revision'],
   [`INSERT INTO private.worker_ai_saves SELECT '${id(999)}',account_id,'${id(998)}',receipt,'2026-12-05' FROM private.worker_ai_saves WHERE account_id='${id(10)}'`,['NO_SAFE_MATCH','INHERITED_STANDARD','NO_SAFE_MATCH'],'later worker save'],
  ];
  for(const [sql,expected,label] of cases){await db.exec('BEGIN');try{await db.exec(sql);await verify(db,expected,label);}finally{await db.exec('ROLLBACK');}}
  const scoped=await db.query('SELECT worker_account_id,tier FROM private.taxonomy_scope_fit_batch_v2($1,$2,$3)',[NEED,[id(20)],'ON_SITE']);
  assert.deepEqual(scoped.rows,[{worker_account_id:id(20),tier:'INHERITED_STANDARD'}]);
  const empty=await db.query('SELECT * FROM private.taxonomy_scope_fit_batch_v2($1,$2,$3)',[NEED,[],'ON_SITE']);assert.deepEqual(empty.rows,[]);
  for(const value of [null,'UNKNOWN'])assert.equal((await db.query('SELECT private.taxonomy_scope_fit_v2($1,$2,$3) v',[NEED,id(10),value])).rows[0].v,'NO_SAFE_MATCH');
  const explainBody=source.split('AS $function$')[1].split('$function$;')[0]
   .replace(/^\s*BEGIN\s+RETURN QUERY\s*/,'').replace(/\s*END;\s*$/,'')
   .replace(/\bp_need_id\b/g,'$1').replace(/\bp_worker_account_ids\b/g,'$2').replace(/\bp_scope\b/g,'$3');
  await db.exec("CREATE TEMP TABLE m02_bench_result(result jsonb);INSERT INTO m02_bench_result VALUES('{}');");
  await db.exec('PREPARE m02_taxonomy_explain(uuid,uuid[],text) AS '+explainBody);
  await db.exec(fs.readFileSync(path.join(base,'explain-fixture.sql'),'utf8'));
  assert.equal((await db.query("SELECT count(*)::int n FROM pg_prepared_statements WHERE name='m02_taxonomy_explain'")).rows[0].n,0);
  assert.equal(typeof (await db.query("SELECT result->'taxonomyGenericPlan' p FROM m02_bench_result")).rows[0].p.scalarExecutionMs,'number');
 }finally{await db.close();}
});
