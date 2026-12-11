'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const root=path.resolve(__dirname,'..');
const compiled=fs.readFileSync(path.join(root,'scripts/lab/distribution-integral-20261211/orchestration.sql'),'utf8');
const before=JSON.parse(fs.readFileSync(path.join(root,'scripts/lab/distribution-integral-20261211/lab-preimages.json'),'utf8'));
const currentAdmission=before.functions.find(r=>r.name==='dispatch_cheap_candidate_admitted').definition
 .replace('FUNCTION private.dispatch_cheap_candidate_admitted(', 'FUNCTION private.dispatch_current_candidate_admitted_v2(');
const uid=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
async function fixture(){
 const db=new PGlite();
 await db.exec(`CREATE SCHEMA private;CREATE SCHEMA auth;CREATE SCHEMA extensions;
 CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role;
 CREATE TABLE public.app_accounts(id uuid PRIMARY KEY);
 CREATE TABLE public.app_profiles(id uuid PRIMARY KEY,account_id uuid,kind text,profile_status text,worker_dispatch_eligible_since timestamptz);
 CREATE TABLE public.needs(id uuid PRIMARY KEY,requester_account_id uuid,status text,revision integer,published_at timestamptz,
 execution_location_mode text,approx_geog text,classified boolean DEFAULT true);
 CREATE TABLE public.worker_match_preferences(worker_profile_id uuid,proactive_notifications boolean,approximate_geog text);
 CREATE TABLE private.taxonomy_confirmed_worker_modes_v1(worker_account_id uuid,category_id uuid,active boolean);
 CREATE TABLE public.opportunity_deliveries(worker_account_id uuid,worker_profile_id uuid,need_id uuid,need_revision integer);
 CREATE TABLE public.marketplace_responses(id uuid,need_id uuid,worker_account_id uuid,status text,created_at timestamptz,submitted_against_need_revision integer,response_kind text);
 CREATE TABLE private.dispatch_schedule(need_id uuid PRIMARY KEY,next_run_at timestamptz);
 CREATE TABLE private.m02_current_facts(pid uuid PRIMARY KEY,service boolean DEFAULT true,area boolean DEFAULT true,
 calendar_free boolean DEFAULT true,unblocked boolean DEFAULT true,same_world boolean DEFAULT true,identity boolean DEFAULT true);
 CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS $$SELECT nullif(current_setting('request.jwt.claim.role',true),'')$$;
 CREATE FUNCTION extensions.ST_DWithin(text,text,numeric) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$SELECT true$$;
 CREATE FUNCTION private.worker_saved_areas_v1(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT '[]'::jsonb$$;
 CREATE FUNCTION private.need_service_path_categories_v1(uuid) RETURNS uuid[] LANGUAGE sql STABLE AS $$SELECT null::uuid[]$$;
 CREATE FUNCTION private.taxonomy_need_scope_admitted_v2(uuid,text) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT classified FROM public.needs WHERE id=$1$$;
 CREATE FUNCTION private.worker_need_match_v1(uuid,uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT f.service AND f.area AND f.calendar_free AND f.unblocked AND f.same_world AND f.identity
  AND p.account_id<>n.requester_account_id AND p.profile_status='ACTIVE'
 FROM private.m02_current_facts f JOIN public.app_profiles p ON p.id=f.pid CROSS JOIN public.needs n WHERE f.pid=$2 AND n.id=$1$$;
 CREATE FUNCTION private.match_detail(uuid,uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object('dispatchEligible',private.worker_need_match_v1($1,$2))$$;
 CREATE FUNCTION private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT false$$;
 CREATE FUNCTION private.enqueue_dispatch(uuid,timestamptz) RETURNS void LANGUAGE sql AS $$INSERT INTO private.dispatch_schedule VALUES($1,$2) ON CONFLICT DO NOTHING$$;
 INSERT INTO public.app_accounts SELECT ('00000000-0000-4000-8000-'||lpad(n::text,12,'0'))::uuid FROM generate_series(1,10)n;
 INSERT INTO public.app_profiles SELECT id,id,'WORKER','ACTIVE',now()-interval '1 day' FROM public.app_accounts WHERE id<>'${uid(10)}';
 INSERT INTO public.worker_match_preferences SELECT id,true,null FROM public.app_profiles;
 INSERT INTO private.m02_current_facts(pid) SELECT id FROM public.app_profiles;
 UPDATE private.m02_current_facts SET service=false WHERE pid='${uid(2)}';
 UPDATE public.worker_match_preferences SET proactive_notifications=false WHERE worker_profile_id='${uid(4)}';
 UPDATE private.m02_current_facts SET unblocked=false WHERE pid='${uid(5)}';
 UPDATE private.m02_current_facts SET area=false WHERE pid='${uid(6)}';
 UPDATE private.m02_current_facts SET calendar_free=false WHERE pid='${uid(7)}';
 UPDATE private.m02_current_facts SET identity=false WHERE pid='${uid(8)}';
 UPDATE private.m02_current_facts SET same_world=false WHERE pid='${uid(9)}';`);
 await db.exec(currentAdmission+`;REVOKE ALL ON FUNCTION private.dispatch_current_candidate_admitted_v2(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
  CREATE FUNCTION private.worker_need_fit_batch_v1(uuid,uuid[]) RETURNS TABLE(pid uuid,uid uuid,fit jsonb,dispatch_current boolean)
  LANGUAGE sql STABLE AS $$SELECT p.id,p.account_id,private.match_detail($1,p.id),private.dispatch_current_candidate_admitted_v2($1,p.id)
   FROM public.app_profiles p WHERE p.kind='WORKER' AND ($2 IS NULL OR p.id=ANY($2))$$;`);
 await db.exec(compiled);
 await db.exec(`CREATE TRIGGER needs_enqueue_dispatch AFTER INSERT OR UPDATE OF status,revision ON public.needs
 FOR EACH ROW EXECUTE FUNCTION private.enqueue_on_need_change();`);
 return db;
}
async function publish(db,n=100){
 await db.exec(`INSERT INTO public.needs(id,requester_account_id,status,revision,published_at,execution_location_mode)
 VALUES('${uid(n)}','${uid(10)}','DRAFT',1,now(),'REMOTE');
 UPDATE public.needs SET status='PUBLISHED' WHERE id='${uid(n)}';`);
}
async function candidates(db,n=100){return (await db.query('SELECT uid FROM private.dispatch_candidates_v2($1,100) ORDER BY uid',[uid(n)])).rows.map(r=>r.uid);}
test('SQL-M02 original membership survives later service, area, mode-independent, opt-in, block, calendar, world and identity changes',async()=>{
 const db=await fixture();try{
  await publish(db);
  // Independent expected accounts: only A and C were eligible at publication.
  assert.deepEqual(await candidates(db),[uid(1),uid(3)]);
  await db.exec(`UPDATE private.m02_current_facts SET service=true,area=true,calendar_free=true,unblocked=true,same_world=true,identity=true;
   UPDATE public.worker_match_preferences SET proactive_notifications=true;`);
  assert.deepEqual(await candidates(db),[uid(1),uid(3)]);
  assert.deepEqual((await db.query(`SELECT private.dispatch_current_candidate_admitted_v2('${uid(100)}','${uid(2)}') AS current,
   private.dispatch_cheap_candidate_admitted('${uid(100)}','${uid(2)}') AS original`)).rows,[{current:true,original:false}]);
  await db.exec(`INSERT INTO public.opportunity_deliveries VALUES('${uid(1)}','${uid(1)}','${uid(100)}',1);`);
  assert.deepEqual(await candidates(db),[uid(3)]);
  await db.exec(`UPDATE private.m02_current_facts SET unblocked=false WHERE pid='${uid(3)}'`);
  assert.deepEqual(await candidates(db),[],'current block still suppresses an original member');
  await db.exec(`UPDATE private.m02_current_facts SET unblocked=true WHERE pid='${uid(3)}';
   UPDATE public.needs SET revision=2 WHERE id='${uid(100)}';`);
  assert.deepEqual(await candidates(db),[uid(3)],'editing a task cannot create a later audience or notify A twice');
  assert.deepEqual((await db.query(`SELECT captured_revision,member_count FROM private.dispatch_publications_v1 WHERE need_id='${uid(100)}'`)).rows,
   [{captured_revision:1,member_count:2}]);
 }finally{await db.close();}
});
test('SQL-M02 empty original audience stays empty, and missing classification rolls publication back atomically',async()=>{
 const db=await fixture();try{
  await db.exec('UPDATE public.worker_match_preferences SET proactive_notifications=false');
  await publish(db,101);await db.exec('UPDATE public.worker_match_preferences SET proactive_notifications=true');
  assert.deepEqual(await candidates(db,101),[]);
  await db.exec(`INSERT INTO public.needs(id,requester_account_id,status,revision,published_at,execution_location_mode,classified)
   VALUES('${uid(102)}','${uid(10)}','DRAFT',1,now(),'REMOTE',false);`);
  await assert.rejects(db.exec(`UPDATE public.needs SET status='PUBLISHED' WHERE id='${uid(102)}'`),/DISPATCH_PUBLICATION_NOT_CLASSIFIED/);
  assert.equal((await db.query(`SELECT status FROM public.needs WHERE id='${uid(102)}'`)).rows[0].status,'DRAFT');
  assert.equal((await db.query(`SELECT count(*)::int AS n FROM private.dispatch_publications_v1 WHERE need_id='${uid(102)}'`)).rows[0].n,0);
 }finally{await db.close();}
});
test('SQL-M02 membership and capture are private, and live eligibility never grants an absent original membership',async()=>{
 const db=await fixture();try{
  await publish(db);
  const r=(await db.query(`SELECT has_table_privilege('authenticated','private.dispatch_publication_members_v1','SELECT') AS readable,
   has_table_privilege('service_role','private.dispatch_publication_members_v1','INSERT') AS writable,
   has_function_privilege('authenticated','private.capture_dispatch_publication_v1(uuid)','EXECUTE') AS capturable,
   has_function_privilege('anon','private.dispatch_current_candidate_admitted_v2(uuid,uuid)','EXECUTE') AS current_callable`)).rows[0];
  assert.deepEqual(r,{readable:false,writable:false,capturable:false,current_callable:false});
  await db.exec(`DELETE FROM public.app_accounts WHERE id='${uid(3)}';`);
  assert.deepEqual(await candidates(db),[uid(1)],'erased account membership is removed by FK cascade');
 }finally{await db.close();}
});
