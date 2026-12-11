'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {fixture,NEED,OWNER,WORKER,PROFILE,ABSENT,root}=require('./distribution-batch-fit.fixture.cjs');
const source=fs.readFileSync(path.join(root,'asof-context.sql'),'utf8');
const functionBody=name=>{
 const start=source.indexOf('CREATE OR REPLACE FUNCTION private.'+name+'(');assert.ok(start>=0,name);
 const end=source.indexOf('$function$;',start);assert.ok(end>start,name);return source.slice(start,end+'$function$;'.length);
};
const currentWrapper=source.slice(source.indexOf('CREATE OR REPLACE FUNCTION private.worker_need_fit_v1('),source.indexOf('CREATE OR REPLACE FUNCTION private.worker_need_geo_area_v1('));

test('one existing fit body has identical current and explicit factual results for all 320 first-refusal cases',async()=>{
 const db=await fixture();
 try{
  await db.exec(`CREATE FUNCTION private.worker_need_geo_context_v1(n public.needs,p public.app_profiles,c jsonb)
   RETURNS TABLE(area boolean,dist numeric,radius numeric) LANGUAGE sql STABLE AS $$
   SELECT CASE WHEN c IS NULL THEN f.geo_area ELSE (c#>>'{geo,area}')::boolean END,
    CASE WHEN c IS NULL THEN f.geo_dist ELSE (c#>>'{geo,dist}')::numeric END,
    CASE WHEN c IS NULL THEN f.geo_radius ELSE (c#>>'{geo,radius}')::numeric END
   FROM private.fixture f WHERE f.account_id=(p).account_id $$;
   CREATE FUNCTION private.worker_need_time_context_v1(nid uuid,pid uuid,c jsonb) RETURNS integer LANGUAGE sql STABLE AS $$
   SELECT CASE WHEN c IS NULL THEN f.time_tier ELSE (c->>'timeTier')::integer END
   FROM private.fixture f JOIN public.app_profiles p ON p.account_id=f.account_id WHERE p.id=pid $$;`);
  await db.exec(functionBody('worker_need_fit_context_v1'));await db.exec(currentWrapper);
  let pairs=0;
  for(const mode of ['STATIONARY','REMOTE'])for(const scopes of [['EXACT','NO_SAFE_MATCH'],['NO_SAFE_MATCH','EXACT'],['INHERITED_STANDARD','EXACT'],['NO_SAFE_MATCH','NO_SAFE_MATCH']])
   for(const geo of [true,false])for(const condition of ['normal','blocked','world','identity','calendar','draft','own','combined','null_geo','tier2']){
    await db.query('UPDATE public.needs SET execution_location_mode=$1,requester_account_id=$2,verified_identity_required=$3',
     [mode,condition==='own'?WORKER:OWNER,['identity','combined'].includes(condition)]);
    await db.query('UPDATE public.app_profiles SET profile_status=$1',[condition==='draft'?'DRAFT':'ACTIVE']);
    await db.query(`UPDATE private.fixture SET on_tier=$1,remote_tier=$2,geo_area=$3,blocked=$4,same_world=$5,identity_ok=$6,time_tier=$7`,
     [...scopes,condition==='null_geo'?null:geo,['blocked','combined'].includes(condition),!['world','combined'].includes(condition),!['identity','combined'].includes(condition),condition==='calendar'?null:condition==='tier2'?2:1]);
    const context=(await db.query(`SELECT jsonb_build_object('contract','MATCHING_INPUTS_V1','task',jsonb_build_object('need',to_jsonb(n)),
     'profile',to_jsonb(p),'blocked',f.blocked,'sameWorld',f.same_world,'identityAdmitted',f.identity_ok,
     'onTier',f.on_tier,'remoteTier',f.remote_tier,'geo',jsonb_build_object('area',f.geo_area,'dist',f.geo_dist,'radius',f.geo_radius),
     'calendar','[]'::jsonb,'savedAreas','[]'::jsonb,'at',statement_timestamp(),'timeTier',f.time_tier) c
     FROM public.needs n CROSS JOIN public.app_profiles p JOIN private.fixture f ON f.account_id=p.account_id`)).rows[0].c;
    const result=(await db.query(`SELECT flag,private.worker_need_fit_before_m02($1,$2,flag) before,
     private.worker_need_fit_v1($1,$2,flag) current,private.worker_need_fit_context_v1($1,$2,flag,$3) factual
     FROM (VALUES(false),(true)) flags(flag)`,[NEED,PROFILE,context])).rows;
    for(const r of result){assert.deepEqual(r.current,r.before,JSON.stringify({mode,scopes,geo,condition,flag:r.flag,current:true}));
     assert.deepEqual(r.factual,r.before,JSON.stringify({mode,scopes,geo,condition,flag:r.flag,factual:true}));pairs++;}
   }
  assert.equal(pairs,320);
  for(const [nid,pid] of [[ABSENT,PROFILE],[NEED,ABSENT]]){
   const r=(await db.query('SELECT private.worker_need_fit_v1($1,$2,true) current,private.worker_need_fit_before_m02($1,$2,true) before',[nid,pid])).rows[0];assert.deepEqual(r.current,r.before);
  }
  await assert.rejects(db.query('SELECT private.worker_need_fit_context_v1($1,$2,false,$3)',[NEED,PROFILE,{task:{need:{id:NEED}},profile:{id:PROFILE}}]),/DISPATCH_MATCH_INPUTS_INVALID/);
 }finally{await db.close();}
});
