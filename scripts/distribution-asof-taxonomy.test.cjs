'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const {fixture,historical,id,NEED,CHILD,BROAD,accounts}=require('./distribution-asof-taxonomy.fixture.cjs');
test('the shared typed-row taxonomy owner preserves all provenance refusals and factual original membership',async()=>{
 const db=await fixture();
 try{
  const admitted=['EXACT','INHERITED_STANDARD','NO_SAFE_MATCH'],refused=admitted.map(()=>'NO_SAFE_MATCH');
  const verify=async(expected,label)=>{
   for(const scope of ['ON_SITE','REMOTE']){
    const current=(await db.query(`SELECT private.taxonomy_scope_fit_before_m02($1,a,$2) original,
     private.taxonomy_scope_fit_v2($1,a,$2) shared FROM unnest($3::uuid[]) a ORDER BY a`,[NEED,scope,accounts])).rows;
    for(const r of current)assert.equal(r.shared,r.original,`${label}/${scope} old/new current`);
    assert.deepEqual(current.map(r=>r.shared),typeof expected==='function'?expected(scope):expected,`${label}/${scope} expected`);
    assert.deepEqual(await historical(db,scope),admitted,`${label}/${scope} frozen publication`);
   }
  };
  await verify(admitted,'baseline');
  const cases=[
   ["UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=false",refused,'inactive'],
   ["UPDATE private.work_taxonomy_worker_capabilities SET updated_at=confirmed_at+interval '1 second'",refused,'unconfirmed edit'],
   ["UPDATE private.work_taxonomy_worker_capabilities SET origin='OTHER'",refused,'origin'],
   ["UPDATE private.work_taxonomy_worker_capabilities SET confirmed_at=confirmed_at-interval '1 second'",refused,'confirmation'],
   ["UPDATE private.worker_ai_saves SET receipt=jsonb_set(receipt,'{authoritative}','false')",refused,'receipt authority'],
   ["UPDATE private.worker_ai_saves SET receipt=jsonb_set(receipt,'{profileStatus}','\"DRAFT\"')",refused,'saved profile status'],
   [`UPDATE private.worker_ai_saves SET receipt=jsonb_set(receipt,'{profileId}',to_jsonb('${id(999)}'::text))`,refused,'saved profile identity'],
   ["UPDATE private.worker_ai_saves SET created_at='2026-12-03'",refused,'save after binding'],
   ["UPDATE private.work_taxonomy_review_batches_v1 SET purpose='NEED_SERVICE'",refused,'batch purpose'],
   ["UPDATE private.work_taxonomy_review_batches_v1 SET result=jsonb_set(result,'{status}','\"DRAFT\"')",refused,'batch status'],
   ["UPDATE private.work_taxonomy_review_batches_v1 SET result=jsonb_set(result,'{items}','[]')",refused,'batch unsigned item'],
   ["UPDATE private.work_taxonomy_worker_bindings_v1 SET catalog_version=2",refused,'catalog version'],
   ["UPDATE private.work_taxonomy_worker_bindings_v1 SET bound_at='2026-12-04'",refused,'binding time'],
   ["UPDATE public.app_profiles SET profile_status='DRAFT'",refused,'draft profile'],
   ["UPDATE private.worker_execution_mode_choices SET consent_source='AUTOMATIC'",refused,'automatic consent'],
   ["UPDATE private.worker_execution_mode_choices SET modes=ARRAY['REMOTE']",s=>s==='REMOTE'?admitted:refused,'scope consent'],
   ["UPDATE private.worker_execution_mode_choices SET confirmed_at='2026-12-04'",refused,'consent time'],
   ["UPDATE private.fixture_admission SET admitted=false",refused,'task admission'],
   ["UPDATE private.fixture_path SET mode_supported=false",refused,'path support'],
   ["UPDATE public.need_requirement_details SET handoff=NULL",s=>s==='REMOTE'?refused:admitted,'remote handoff'],
   ["UPDATE private.taxonomy_confirmed_worker_modes_v1 SET handoff='{\"required\":true}' WHERE execution_scope='REMOTE'",s=>s==='REMOTE'?refused:admitted,'changed handoff'],
   [`INSERT INTO private.work_taxonomy_worker_capabilities VALUES('${id(20)}','${CHILD}','2026-12-02',true,'WORKER_CONFIRMED','2026-12-02')`,['EXACT','NO_SAFE_MATCH','NO_SAFE_MATCH'],'directional exclusion'],
   [`UPDATE public.needs SET requester_account_id='${id(10)}'`,['NO_SAFE_MATCH','INHERITED_STANDARD','NO_SAFE_MATCH'],'own task'],
   ["UPDATE public.needs SET execution_location_mode='REMOTE'",s=>s==='REMOTE'?admitted:refused,'remote task'],
   ["UPDATE public.needs SET execution_location_mode='UNKNOWN'",refused,'unknown task'],
   ["UPDATE public.needs SET revision=NULL",refused,'missing revision'],
   [`INSERT INTO private.worker_ai_saves SELECT '${id(999)}',account_id,'${id(998)}',receipt,'2026-12-05' FROM private.worker_ai_saves WHERE account_id='${id(10)}'`,['NO_SAFE_MATCH','INHERITED_STANDARD','NO_SAFE_MATCH'],'later save'],
  ];
  for(const [sql,expected,label] of cases){await db.exec('BEGIN');try{await db.exec(sql);await verify(expected,label);}finally{await db.exec('ROLLBACK');}}
  // A worker who was irrelevant originally can become relevant for ZA MENE;
  // the publication predicate still reads the old sibling capability facts.
  await db.query('UPDATE private.taxonomy_confirmed_worker_modes_v1 SET category_id=$1 WHERE worker_account_id=$2',[BROAD,id(30)]);
  await db.query('UPDATE private.work_taxonomy_worker_capabilities SET category_id=$1 WHERE worker_account_id=$2',[BROAD,id(30)]);
  await db.query(`UPDATE private.work_taxonomy_review_batches_v1 SET result=jsonb_set(result,'{items}',
   jsonb_build_array(jsonb_build_object('categoryId',$1::uuid,'mode','ON_SITE'),jsonb_build_object('categoryId',$1::uuid,'mode','REMOTE','handoff','{"required":false}'::jsonb)))
   WHERE owner_account_id=$2`,[BROAD,id(30)]);
  await verify(['EXACT','INHERITED_STANDARD','INHERITED_STANDARD'],'later newly relevant service');
  await assert.rejects(db.query('SELECT private.dispatch_match_fact_backfill_v1()'),/DISPATCH_FACT_BACKFILL_REQUIRES_EMPTY_HISTORY/);
 }finally{await db.close();}
});
