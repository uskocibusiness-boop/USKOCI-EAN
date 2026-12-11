'use strict';
// PGlite diagnostic, never a native latency or R13 qualification claim.
const {performance}=require('node:perf_hooks');
const {fixture,id,NEED,source}=require('../../distribution-batch-taxonomy.fixture.cjs');
(async()=>{
 const db=await fixture();
 try{
  await db.exec(`CREATE TEMP TABLE scale AS SELECT md5('local-scale-account-'||n)::uuid account,
   md5('local-scale-profile-'||n)::uuid profile,md5('local-scale-review-'||n)::uuid review,
   md5('local-scale-request-'||n)::uuid request FROM generate_series(1,1000)n;
   INSERT INTO public.app_profiles SELECT s.profile,s.account,'WORKER','ACTIVE' FROM scale s;
   INSERT INTO private.worker_ai_saves SELECT s.review,s.account,s.request,jsonb_set(v.receipt,'{profileId}',to_jsonb(s.profile::text)),v.created_at
    FROM scale s CROSS JOIN private.worker_ai_saves v WHERE v.account_id='${id(10)}';
   INSERT INTO private.work_taxonomy_review_batches_v1 SELECT s.account,s.request,s.review,v.purpose,v.catalog_version,v.result
    FROM scale s CROSS JOIN private.work_taxonomy_review_batches_v1 v WHERE v.owner_account_id='${id(10)}';
   INSERT INTO private.work_taxonomy_worker_bindings_v1 SELECT s.account,s.request,s.review,s.profile,v.catalog_version,v.bound_at,v.result
    FROM scale s CROSS JOIN private.work_taxonomy_worker_bindings_v1 v WHERE v.owner_account_id='${id(10)}';
   INSERT INTO private.work_taxonomy_worker_capabilities SELECT s.account,v.category_id,v.confirmed_at,v.excluded,v.origin,v.updated_at
    FROM scale s CROSS JOIN private.work_taxonomy_worker_capabilities v WHERE v.worker_account_id='${id(10)}';
   INSERT INTO private.taxonomy_confirmed_worker_modes_v1 SELECT s.account,v.category_id,v.execution_scope,s.review,s.request,v.confirmed_at,v.active,v.handoff
    FROM scale s CROSS JOIN private.taxonomy_confirmed_worker_modes_v1 v WHERE v.worker_account_id='${id(10)}';
   INSERT INTO private.worker_execution_mode_choices SELECT s.profile,s.account,v.modes,v.consent_source,v.confirmed_at
    FROM scale s CROSS JOIN private.worker_execution_mode_choices v WHERE v.worker_account_id='${id(10)}';
   CREATE INDEX ON private.taxonomy_confirmed_worker_modes_v1(worker_account_id,category_id,execution_scope);
   CREATE INDEX ON private.taxonomy_confirmed_worker_modes_v1(category_id,execution_scope,worker_account_id) WHERE active;
   CREATE INDEX ON private.work_taxonomy_worker_capabilities(worker_account_id,category_id);
   CREATE UNIQUE INDEX ON private.worker_ai_saves(account_id,client_request_id);
   CREATE UNIQUE INDEX ON private.worker_ai_saves(review_id);
   CREATE UNIQUE INDEX ON private.work_taxonomy_review_batches_v1(owner_account_id,request_key);
   CREATE UNIQUE INDEX ON private.work_taxonomy_worker_bindings_v1(owner_account_id,request_key);
   CREATE UNIQUE INDEX ON private.worker_execution_mode_choices(worker_profile_id);
   ANALYZE;`);
  const probe=async label=>{
   let t=performance.now();const rows=(await db.query('SELECT count(*)::int n FROM private.taxonomy_scope_fit_batch_v2($1,NULL,$2)',[NEED,'ON_SITE'])).rows[0].n;
   const batchMs=performance.now()-t;t=performance.now();
   for(let i=0;i<10;i++)await db.query('SELECT private.taxonomy_scope_fit_v2($1,$2,$3)',[NEED,id(10),'ON_SITE']);
   const scalar10Ms=performance.now()-t;
   return {label,rows,batchMs,scalar10Ms};
  };
  const current=await probe('CURRENT_CANONICAL_OWNER');
  const first=source.slice(0,source.indexOf('REVOKE ALL ON FUNCTION private.taxonomy_scope_fit_batch_v2'));
  const parts=first.split('AS $function$');
  const body=parts[1].split('$function$;')[0].replace(/^\s*BEGIN\s+RETURN QUERY\s*/,'').replace(/\s*END;\s*$/,'');
  const sqlLanguage=parts[0].replace('LANGUAGE plpgsql STABLE','LANGUAGE sql STABLE')
   .replace("SET plan_cache_mode TO 'force_generic_plan'",'')+'AS $function$'+body+'$function$;';
  await db.exec(sqlLanguage);
  const sqlPlan=await probe('SAME_QUERY_SQL_LANGUAGE_IN_LOCAL_DB_ONLY');
  const custom=first.replace("SET plan_cache_mode TO 'force_generic_plan'","SET plan_cache_mode TO 'force_custom_plan'");
  await db.exec(custom);
  const customPlan=await probe('SAME_SQL_PLPGSQL_CUSTOM_PLAN_IN_LOCAL_DB_ONLY');
  const t=performance.now();
  for(let i=0;i<10;i++)await db.query('SELECT private.taxonomy_scope_fit_before_m02($1,$2,$3)',[NEED,id(10),'ON_SITE']);
  console.log(JSON.stringify({scope:'PGLITE_CONTROLLED_PATH_HANDOFF_1003_ACCOUNTS_NOT_NATIVE_TIMING',
   current,sqlPlan,customPlan,originalScalar10Ms:performance.now()-t,persistedDatabaseMutations:false},null,2));
 }finally{await db.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
