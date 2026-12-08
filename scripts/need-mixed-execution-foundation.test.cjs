'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const candidateSource = name => readFileSync(join(__dirname, 'sql', 'need_mixed_execution_'+name+'_candidate.sql'), 'utf8');
// Only an isolated fixture may skip the source-only fence.
const sourceFence = "DO $source_only$ BEGIN RAISE EXCEPTION 'NEED_MIXED_EXECUTION_SOURCE_ONLY'; END $source_only$;";
const candidateBody = name => {
  const source = candidateSource(name);
  assert.equal(source.split(sourceFence).length,2,'candidate must contain exactly one source-only fence');
  return source.replace(sourceFence,'');
};
const sql = candidateBody('foundation');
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

// The second source-only candidate modifies the actual captured matcher and
// candidate bodies. Auth/world, calendar, reputation and GIS are fixture inputs;
// no claims about hosted latency, PostGIS indexes or application admission.
test('mixed matcher keeps service and area in one scope and both dispatch readers admit remote workers once', async t => {
  const db = new PGlite();
  const matching = candidateBody('matching');
  const captured = JSON.parse(readFileSync(join(__dirname,'sql/r13_native_matcher_20261108.preimage.json'),'utf8')).functions;
  const crypto = require('node:crypto');
  const account = n => id(n+100), profile = n => id(n+200);
  const need=id(1), cat=id(10), legacy=id(2);
  try {
    await schema(db);
    await db.exec(`CREATE SCHEMA extensions; CREATE DOMAIN extensions.geography AS text;
      ALTER TABLE public.needs ADD COLUMN requester_account_id uuid, ADD COLUMN category text,
        ADD COLUMN required_skills text[] DEFAULT '{}', ADD COLUMN verified_identity_required boolean DEFAULT false,
        ADD COLUMN task_country_code text DEFAULT 'RS', ADD COLUMN approximate_city text,
        ADD COLUMN approximate_lat numeric, ADD COLUMN approximate_lng numeric, ADD COLUMN approx_geog extensions.geography,
        ADD COLUMN published_at timestamptz DEFAULT now(), ADD COLUMN starts_at timestamptz;
      ALTER TABLE private.taxonomy_confirmed_worker_modes_v1 ADD COLUMN handoff jsonb;
      CREATE TABLE public.need_requirement_details(need_id uuid PRIMARY KEY,handoff jsonb);
      CREATE TABLE public.app_profiles(id uuid PRIMARY KEY,account_id uuid,kind text DEFAULT 'WORKER',profile_status text DEFAULT 'ACTIVE',
        city text,operating_country_code text DEFAULT 'RS',radius_km integer DEFAULT 10,skills text[] DEFAULT '{Lektura}',
        exclusions text[] DEFAULT '{}',rating_worker numeric,worker_dispatch_eligible_since timestamptz DEFAULT now()-interval '1 day');
      CREATE TABLE public.worker_match_preferences(worker_profile_id uuid PRIMARY KEY,worker_account_id uuid,approximate_geog extensions.geography,
        approximate_lat numeric,approximate_lng numeric,timezone text,proactive_notifications boolean DEFAULT true);
      CREATE TABLE public.marketplace_responses(id uuid PRIMARY KEY,need_id uuid,worker_account_id uuid,status text,
        created_at timestamptz,response_kind text,submitted_against_need_revision integer);
      CREATE TABLE public.opportunity_deliveries(need_id uuid,worker_account_id uuid,need_revision integer,created_at timestamptz DEFAULT now());
      CREATE TABLE private.taxonomy_match_scope_control_v1(singleton boolean,enabled boolean);
      INSERT INTO private.taxonomy_match_scope_control_v1 VALUES(true,true);
      CREATE TABLE private.fixture_saved_areas(account_id uuid PRIMARY KEY,areas jsonb);
      CREATE TABLE private.fixture_notify_usage(account_id uuid PRIMARY KEY,used integer);
      CREATE FUNCTION extensions.fixture_distance(extensions.geography,extensions.geography) RETURNS double precision LANGUAGE sql IMMUTABLE AS $$select abs($1::numeric-$2::numeric)*111000.0$$;
      CREATE FUNCTION extensions.st_dwithin(extensions.geography,extensions.geography,double precision) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$select extensions.fixture_distance($1,$2)<=$3$$;
      CREATE OPERATOR extensions.<->(leftarg=extensions.geography,rightarg=extensions.geography,function=extensions.fixture_distance);
      CREATE FUNCTION private.worker_saved_areas_v1(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$select coalesce((select areas from private.fixture_saved_areas where account_id=$1),'[]'::jsonb)$$;
      CREATE FUNCTION private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$select exists(select 1 from jsonb_array_elements($1) a where a->>'city'=$4)$$;
      CREATE FUNCTION private.effective_radius_km(integer) RETURNS numeric LANGUAGE sql IMMUTABLE AS $$select $1::numeric$$;
      CREATE FUNCTION private.haversine_km(numeric,numeric,numeric,numeric) RETURNS numeric LANGUAGE sql IMMUTABLE AS $$select abs($1-$3)*111$$;
      CREATE FUNCTION private.taxonomy_requirement_tier_inherited_v1(uuid,uuid) RETURNS text LANGUAGE sql STABLE AS $$select case when exists(select 1 from private.work_taxonomy_worker_capabilities c where c.category_id=$1 and c.worker_account_id=$2 and not c.excluded) then 'EXACT' else 'NO_SAFE_MATCH' end$$;
      CREATE FUNCTION private.accounts_same_world(uuid,uuid) RETURNS boolean LANGUAGE sql STABLE AS $$select current_setting('fixture.world',true) is distinct from 'denied'$$;
      CREATE FUNCTION private.identity_admitted(uuid) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$select false$$;
      CREATE FUNCTION private.lower_arr(text[]) RETURNS text[] LANGUAGE sql IMMUTABLE AS $$select coalesce(array_agg(lower(x)),array[]::text[]) from unnest($1) x$$;
      CREATE FUNCTION private.work_kinds_v5(text[]) RETURNS text[] LANGUAGE sql IMMUTABLE AS $$select private.lower_arr($1)$$;
      CREATE FUNCTION private.worker_need_time_tier_v1(uuid,uuid) RETURNS integer LANGUAGE sql STABLE AS $$select case when current_setting('fixture.calendar',true)='blocked' then null else 2 end$$;
      CREATE FUNCTION private.taxonomy_handoff_compatible_v1(jsonb,jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$select $1 is null or coalesce($1=$2,false)$$;
      CREATE FUNCTION private.account_reputation(uuid) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$select '{}'::jsonb$$;
      CREATE FUNCTION private.worker_notify_room_v1b(uuid,integer) RETURNS boolean LANGUAGE sql STABLE AS $$select coalesce((select used from private.fixture_notify_usage where account_id=$1),0)<$2$$;`);
    const definitions = ['taxonomy_scope_eligible_v1','taxonomy_handoff_fit_v1','worker_need_fit_v1','worker_need_match_v1','candidate_profile_ids','candidate_profile_ids_v1b','match_detail_without_calendar'];
    for (const name of definitions) {
      const f=captured.find(x=>x.signature.startsWith('private.'+name+'(')); assert.ok(f,name);
      let def=f.definition, expected=f.body_md5;
      if(name==='match_detail_without_calendar') {
        const obsolete=/  if n\.urgent\n[\s\S]*?SAME_DAY_URGENT_NOTIFICATIONS_PAUSED'\); end if;\n/;
        assert.match(def,obsolete); def=def.replace(obsolete,''); expected='2f9e140d4e938f6c7dda8829d41dd04a';
      }
      const body=def.split('AS $function$')[1].split('$function$')[0];
      assert.equal(crypto.createHash('md5').update(body).digest('hex'),expected,name);
      await db.exec(def);
      await db.exec('REVOKE ALL ON FUNCTION '+f.signature+' FROM PUBLIC,anon,authenticated,service_role');
      if(f.acl.includes('service_role=X')) await db.exec('GRANT EXECUTE ON FUNCTION '+f.signature+' TO service_role');
    }
    const dispatch=readFileSync(join(__dirname,'../supabase/migrations/20261128183009_r09_withdrawn_final.sql'),'utf8')
      .match(/CREATE OR REPLACE FUNCTION private\.dispatch_cheap_candidate_admitted\([\s\S]*?\$function\$;/)[0];
    assert.equal(crypto.createHash('md5').update(dispatch.split('AS $function$')[1].split('$function$')[0]).digest('hex'),'bef52250dc03c1f7ea546a58b34b20f8');
    await db.exec(dispatch); await db.exec('REVOKE ALL ON FUNCTION private.dispatch_cheap_candidate_admitted(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role');
    await db.exec(sql);
    await db.query(`INSERT INTO public.needs(id,execution_location_mode,category_id,accepts_remote,requester_account_id,category,approximate_city,approximate_lat,approximate_lng,approx_geog)
      VALUES($1,'STATIONARY',$2,true,$3,'Lektura','Novi Sad',45,19,'45'),($4,'STATIONARY',$2,false,$3,'Lektura','Novi Sad',45,19,'45')`,[need,cat,account(99),legacy]);
    await db.query(`INSERT INTO private.work_taxonomy_categories VALUES($1,'ESTABLISHED');`,[cat]);
    await db.query(`INSERT INTO private.work_taxonomy_category_modes VALUES($1,'ON_SITE'),($1,'REMOTE')`,[cat]);
    await db.query(`INSERT INTO private.work_taxonomy_need_snapshots(need_id,need_revision,category_id,reviewed_by_requester,classification_state,execution_scopes)
      VALUES($1,1,$3,true,'CONFIRMED',ARRAY['ON_SITE','REMOTE']),($2,1,$3,true,'CONFIRMED',NULL)`,[need,legacy,cat]);
    await db.query('INSERT INTO public.need_requirement_details VALUES($1,$2)',[need,JSON.stringify({required:true})]);
    // 1: onsite/near; 2: remote/far; 3: both/near; 4: remote/near but incompatible handoff;
    // 5: onsite/far; 6: both/far but handoff incompatible; 7: both/near with no signed save.
    for (const [n,modes,lat,handoff] of [[1,['ON_SITE'],45,true],[2,['REMOTE'],49,true],[3,['ON_SITE','REMOTE'],45,true],
      [4,['REMOTE'],45,false],[5,['ON_SITE'],49,true],[6,['ON_SITE','REMOTE'],49,false],[7,['ON_SITE','REMOTE'],45,true]]) {
      await db.query('INSERT INTO public.app_profiles(id,account_id,city) VALUES($1,$2,$3)',[profile(n),account(n),lat===45?'Novi Sad':'Niš']);
      await db.query('INSERT INTO public.worker_match_preferences(worker_profile_id,worker_account_id,approximate_geog,approximate_lat,approximate_lng) VALUES($1,$2,$3,$4,19)',[profile(n),account(n),String(lat),lat]);
      await db.query('INSERT INTO private.worker_execution_mode_choices VALUES($1,$2,now())',[account(n),modes]);
      await db.query('INSERT INTO private.work_taxonomy_worker_capabilities VALUES($1,$2,false)',[account(n),cat]);
      if(n!==7) await db.query('INSERT INTO private.worker_ai_saves VALUES($1,$2,$3)',[account(n),id(40),id(41)]);
      for(const mode of modes) await db.query('INSERT INTO private.taxonomy_confirmed_worker_modes_v1 VALUES($1,$2,$3,$4,$5,true,$6)',[account(n),cat,mode,id(40),id(41),JSON.stringify({required:handoff})]);
    }
    const value=async(q,args=[])=>(await db.query(q,args)).rows[0].value;
    const fit=(n,task=need)=>value('SELECT private.worker_need_fit_v1($1,$2,false) AS value',[task,profile(n)]);
    const eligible=(n,task=need)=>value('SELECT private.worker_need_match_v1($1,$2) AS value',[task,profile(n)]);
    const detail=n=>value('SELECT private.match_detail_without_calendar($1,$2) AS value',[need,profile(n)]);
    const candidates=async(cap=null,limit=20,task=need)=>(await db.query('SELECT * FROM private.candidate_profile_ids_v1b($1,$2,$3)',[task,limit,cap])).rows.map(r=>r.worker_profile_id);
    const legacyBefore=await Promise.all([1,2,3,4,5,6,7].map(n=>fit(n,legacy)));
    assert.equal(await eligible(2),false,'preimage loses valid remote candidate');
    assert.deepEqual(await candidates(),[profile(1),profile(3)]);
    await t.test('exact preimage drift stops the candidate atomically',async()=>{
      await db.exec('BEGIN');
      await db.exec(captured.find(x=>x.signature.startsWith('private.worker_need_fit_v1(')).definition.replace('AS $function$','AS $function$\n-- fixture drift'));
      await assert.rejects(db.exec(matching),/MIXED_MATCHING_PREIMAGE_DRIFT/); await db.exec('ROLLBACK');
      await db.exec('BEGIN; GRANT EXECUTE ON FUNCTION private.worker_need_fit_v1(uuid,uuid,boolean) TO authenticated');
      await assert.rejects(db.exec(matching),/MIXED_MATCHING_PREIMAGE_DRIFT/); await db.exec('ROLLBACK');
    });
    await db.exec(matching);
    await t.test('one canonical matcher preserves legacy and admits only the same signed scope plus area or handoff',async()=>{
      assert.deepEqual(await Promise.all([1,2,3,4,5,6,7].map(n=>fit(n,legacy))),legacyBefore);
      const expected=[['ON_SITE'],['REMOTE'],['ON_SITE','REMOTE'],[],[],[],[]];
      for(let i=1;i<=7;i++) {
        const out=await fit(i); assert.equal(await eligible(i),expected[i-1].length>0);
        assert.deepEqual(out.matchingExecutionScopes??[],expected[i-1]);
      }
      assert.equal((await fit(2)).distanceKm,null);
      const remote=await detail(2); assert.equal(remote.dispatchEligible,true); assert.deepEqual(remote.matchingExecutionScopes,['REMOTE']);
      assert.ok(remote.reasonCodes.includes('REMOTE_LOCATION_NOT_REQUIRED')); assert.ok(!remote.reasonCodes.includes('START_PROXIMITY_MATCH'));
      assert.equal((await detail(4)).dispatchEligible,false);
    });
    await t.test('uncapped and capped readers admit a far remote worker once, preserve priority, cap and dedup',async()=>{
      for(const cap of [null,10]) assert.deepEqual(await candidates(cap),[profile(1),profile(3),profile(2)]);
      await db.query('INSERT INTO private.fixture_notify_usage VALUES($1,10)',[account(1)]);
      assert.deepEqual(await candidates(10,2),[profile(3),profile(2)]);
      await db.query('INSERT INTO public.opportunity_deliveries(need_id,worker_account_id,need_revision) VALUES($1,$2,1)',[need,account(3)]);
      assert.deepEqual(await candidates(10),[profile(2)]);
      await db.query('INSERT INTO public.marketplace_responses VALUES($1,$2,$3,\'WITHDRAWN\',now(),\'OFFER\',1)',[id(80),need,account(2)]);
      assert.deepEqual(await candidates(10),[]);
      assert.equal(await eligible(2),true,'dispatch suppression does not hide matching task');
      await db.exec('DELETE FROM public.marketplace_responses; DELETE FROM public.opportunity_deliveries; DELETE FROM private.fixture_notify_usage');
    });
    await t.test('world, exclusion, calendar and signed-revision checks remain authoritative',async()=>{
      for(const setting of ["SET fixture.world='denied'","SET fixture.calendar='blocked'"]) {
        await db.exec(setting); assert.equal(await eligible(2),false); assert.equal((await detail(2)).dispatchEligible,false); assert.deepEqual(await candidates(),[]);
        await db.exec("SET fixture.world='allowed'; SET fixture.calendar='open'");
      }
      await db.query("UPDATE public.app_profiles SET exclusions=ARRAY['Lektura'] WHERE id=$1",[profile(2)]);
      assert.equal(await eligible(2),false);
      await db.query("UPDATE public.app_profiles SET exclusions='{}' WHERE id=$1",[profile(2)]);
      await db.query('UPDATE public.needs SET accepts_remote=false WHERE id=$1',[need]);
      assert.deepEqual(await candidates(),[]); assert.equal(await eligible(1),false,'unsigned narrowing must not reactivate legacy eligibility');
      await db.query('UPDATE public.needs SET accepts_remote=true,revision=2 WHERE id=$1',[need]);
      assert.deepEqual(await candidates(),[]); assert.equal(await eligible(2),false);
    });
  } finally { await db.close(); }
});

test('mixed SQL candidates fail before any DDL when executed without qualification',async()=>{
  const db=new PGlite();
  try {
    await schema(db);
    for (const name of ['foundation','matching']) {
      await assert.rejects(db.exec(candidateSource(name)),/NEED_MIXED_EXECUTION_SOURCE_ONLY/);
      await assert.rejects(db.exec('ALTER TABLE public.needs ADD COLUMN must_not_exist boolean'),/current transaction is aborted/);
      await db.exec('ROLLBACK');
      assert.equal((await db.query("SELECT count(*)::integer n FROM pg_attribute WHERE attrelid='public.needs'::regclass AND attname='accepts_remote'")).rows[0].n,0);
    }
  } finally { await db.close(); }
});

test('signed mixed binder writes one exact revision snapshot only after both modes of the same service are reviewed',async t=>{
  const db=new PGlite();
  const crypto=require('node:crypto');
  const migration=readFileSync(join(__dirname,'../supabase/migrations/20261019104604_service_handoff_signed_matching.sql'),'utf8');
  const modeMigration=readFileSync(join(__dirname,'../supabase/migrations/20261019104047_taxonomy_parent_navigation_and_mode_admission.sql'),'utf8');
  const signature='public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)';
  const def=migration.match(/CREATE OR REPLACE FUNCTION public\.rpc_taxonomy_bind_reviewed_need_service\([\s\S]*?\$function\$;/)[0]
    .replace('BEGIN\n IF coalesce(auth.jwt()', 'BEGIN\n PERFORM private.closure_assert_open(p_owner_account_id);\n IF coalesce(auth.jwt()');
  const body=def.split('AS $function$')[1].split('$function$')[0];
  assert.equal(crypto.createHash('md5').update(body).digest('hex'),'fa0873f285473eb513bdae1302157569');
  const need=id(1),owner=id(2),cat=id(10),otherCat=id(11),review=id(3),request=id(4);
  const geography={mode:'STATIONARY',start:{city:'Novi Sad'},acceptsRemote:true};
  const handoff={required:false};
  const plan=(mode)=>({mode,service:'Lektura',action:'REUSE_EXISTING',categoryId:cat,...(mode==='REMOTE'?{handoff}:{})});
  const item=(mode)=>({mode,service:'Lektura',categoryId:cat});
  const both=[plan('ON_SITE'),plan('REMOTE')],items=[item('ON_SITE'),item('REMOTE')];
  const query=async(q,args=[])=>(await db.query(q,args)).rows[0];
  try {
    await schema(db);
    await db.exec(`CREATE SCHEMA auth; CREATE SCHEMA extensions;
      CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT jsonb_build_object('role',coalesce(current_setting('fixture.jwt',true),'service_role'))$$;
      CREATE FUNCTION private.closure_assert_open(uuid) RETURNS void LANGUAGE plpgsql AS $$BEGIN IF current_setting('fixture.closure',true)='closed' THEN RAISE EXCEPTION 'CLOSURE_BLOCKED'; END IF; END$$;
      CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$SELECT CASE WHEN $2='sha256' THEN sha256(convert_to($1,'UTF8')) END$$;
      CREATE FUNCTION private.taxonomy_normalize_v1(text) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT lower(btrim($1))$$;
      CREATE FUNCTION private.taxonomy_execution_scope_v1(text) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT CASE WHEN $1='REMOTE' THEN 'REMOTE' WHEN $1 IN ('STATIONARY','AREA_BASED','POINT_TO_POINT','MULTI_STOP') THEN 'ON_SITE' END$$;
      ALTER TABLE public.needs ADD COLUMN requester_account_id uuid, ADD COLUMN status text DEFAULT 'DRAFT',ADD COLUMN category text;
      ALTER TABLE private.work_taxonomy_need_snapshots ADD COLUMN catalog_version bigint,ADD COLUMN source text,ADD COLUMN original_category text;
      CREATE TABLE private.work_taxonomy_need_bindings_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,need_id uuid,need_revision integer,category_id uuid,catalog_version bigint,result jsonb,PRIMARY KEY(owner_account_id,request_key));
      CREATE TABLE private.work_taxonomy_review_batches_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,purpose text,result jsonb,plans jsonb,review_digest text,catalog_version bigint,PRIMARY KEY(owner_account_id,request_key));
      CREATE TABLE private.ai_task_reviews(id uuid PRIMARY KEY,account_id uuid,envelope jsonb,policy_binding jsonb);
      CREATE TABLE private.ai_task_review_commands(review_id uuid PRIMARY KEY,account_id uuid,client_request_id uuid,need_id uuid,need_revision integer,state text);
      CREATE TABLE public.need_requirement_details(need_id uuid PRIMARY KEY,handoff jsonb);`);
    await db.exec(modeMigration.match(/CREATE FUNCTION private\.taxonomy_handoff_valid_v1\([\s\S]*?\$function\$;/)[0]);
    await db.exec(def);
    await db.exec('REVOKE ALL ON FUNCTION '+signature+' FROM PUBLIC,anon,authenticated,service_role; GRANT EXECUTE ON FUNCTION '+signature+' TO service_role');
    await db.exec(sql);
    const binding=candidateBody('binding');
    await assert.rejects(db.exec(candidateSource('binding')),/NEED_MIXED_EXECUTION_SOURCE_ONLY/); await db.exec('ROLLBACK');
    await db.query('INSERT INTO private.work_taxonomy_categories VALUES($1,\'ESTABLISHED\'),($2,\'ESTABLISHED\')',[cat,otherCat]);
    await db.query("INSERT INTO private.work_taxonomy_category_modes VALUES($1,'ON_SITE'),($1,'REMOTE'),($2,'REMOTE')",[cat,otherCat]);
    async function reset({plans=both,receipt=items,geo=geography,visibleGeo=geo,visibleHandoff=handoff,savedRemote=true,savedMode='STATIONARY',savedHandoff=handoff,canAccept=true,cmdState='ACCEPTED',digestTamper=false}={}) {
      await db.exec('DELETE FROM private.work_taxonomy_need_bindings_v1; DELETE FROM private.work_taxonomy_need_snapshots; DELETE FROM private.work_taxonomy_review_batches_v1; DELETE FROM private.ai_task_reviews; DELETE FROM private.ai_task_review_commands; DELETE FROM public.need_requirement_details; DELETE FROM public.needs;');
      await db.query('INSERT INTO public.needs(id,execution_location_mode,requester_account_id,category,accepts_remote) VALUES($1,$2,$3,\'Lektura\',$4)',[need,savedMode,owner,savedRemote]);
      if(savedHandoff!==null)await db.query('INSERT INTO public.need_requirement_details VALUES($1,$2)',[need,JSON.stringify(savedHandoff)]);
      const envelope={canAccept,classificationState:'READY',classificationCandidates:plans,location:{geography:geo},publicProjection:[{key:'need.task_geography',status:'CONFIRMED',value:visibleGeo},...(visibleHandoff===null?[]:[{key:'need.handoff',status:'CONFIRMED',value:visibleHandoff}])]};
      const policy={version:1};
      const digest=(await query("SELECT encode(extensions.digest(jsonb_build_object('envelope',$1::jsonb,'policy',$2::jsonb)::text,'sha256'),'hex') AS d",[JSON.stringify(envelope),JSON.stringify(policy)])).d;
      await db.query('INSERT INTO private.ai_task_reviews VALUES($1,$2,$3,$4)',[review,owner,JSON.stringify({...envelope,displayedContentDigest:digest}),JSON.stringify(policy)]);
      await db.query('INSERT INTO private.work_taxonomy_review_batches_v1 VALUES($1,$2,$3,\'NEED_SERVICE\',$4,$5,$6,1)',[owner,request,review,JSON.stringify({status:'COMMITTED',requiresBinding:true,capabilityAuthority:'NONE',notificationAuthority:'NONE',items:receipt}),JSON.stringify(plans),digest]);
      await db.query('INSERT INTO private.ai_task_review_commands VALUES($1,$2,$3,$4,1,$5)',[review,owner,request,need,cmdState]);
      if(digestTamper)await db.query("UPDATE private.ai_task_reviews SET envelope=jsonb_set(envelope,'{location,geography,start,city}','\"Beograd\"') WHERE id=$1",[review]);
    }
    const bind=(who=owner,rev=1)=>query('SELECT '+signature.split('(')[0]+'($1,$2,$3,$4,$5) AS result',[who,request,review,need,rev]);
    const unbound=async()=>{
      assert.equal((await query('SELECT count(*)::integer n FROM private.work_taxonomy_need_snapshots')).n,0);
      assert.equal((await query('SELECT category_id FROM public.needs')).category_id,null);
      assert.equal((await query('SELECT count(*)::integer n FROM private.work_taxonomy_need_bindings_v1')).n,0);
    };
    await reset(); await assert.rejects(bind(),/NEED_BINDER_ADMISSION_NOT_COMMITTED/); await unbound();
    await db.exec(binding);
    await t.test('both reviewed modes bind the same category and one signed revision, with stable replay',async()=>{
      for(const [plans,receipt] of [[both,items],[[...both].reverse(),[...items].reverse()]]) {
        await reset({plans,receipt}); const result=await bind(); assert.equal(result.result.status,'BOUND_NEED_REVISION');
        assert.deepEqual((await query('SELECT execution_scopes FROM private.work_taxonomy_need_snapshots')).execution_scopes,['ON_SITE','REMOTE']);
        assert.equal((await query('SELECT category_id FROM public.needs')).category_id,cat);
        assert.deepEqual(await bind(),result); assert.equal((await query('SELECT count(*)::integer n FROM private.work_taxonomy_need_snapshots')).n,1);
      }
    });
    await t.test('rejects partial, mismatched, unsigned or stale mixed receipts atomically',async()=>{
      for(const [options,error] of [
        [{plans:[both[0]],receipt:[items[0]]},/SERVICE_OR_MODE_STALE/],
        [{plans:[both[0],both[0]],receipt:[items[0],items[0]]},/CATEGORY_RECEIPT_INVALID/],
        [{receipt:[items[0],{...items[1],categoryId:otherCat}]},/CATEGORY_RECEIPT_INVALID/],
        [{geo:{mode:'STATIONARY',start:{city:'Novi Sad'}}},/SCOPE_REVIEW_REQUIRED/],
        [{visibleGeo:{...geography,acceptsRemote:false}},/SCOPE_REVIEW_REQUIRED/],
        [{savedRemote:false},/SCOPE_REVIEW_REQUIRED/],
        [{savedHandoff:{required:true,shippingCountries:['RS']}},/HANDOFF_STALE/],
        [{visibleHandoff:{required:true,shippingCountries:['RS']}},/HANDOFF_STALE/],
        [{canAccept:false},/REVIEW_NOT_BOUND/],
        [{cmdState:'DRAFT'},/SAVE_REQUIRED/],
        [{digestTamper:true},/REVIEW_DIGEST_INVALID/],
      ]) { await reset(options); await assert.rejects(bind(),error); await unbound(); }
      await reset(); await db.query('UPDATE public.needs SET revision=2 WHERE id=$1',[need]);
      await assert.rejects(bind(),/CURRENT_REVISION_REQUIRED/); await unbound();
      await reset(); await db.query("DELETE FROM private.work_taxonomy_category_modes WHERE category_id=$1 AND execution_scope='REMOTE'",[cat]);
      await assert.rejects(bind(),/CATEGORY_RETIRED/); await unbound();
      await db.query("INSERT INTO private.work_taxonomy_category_modes VALUES($1,'REMOTE')",[cat]);
      await reset(); await db.exec("SET fixture.jwt='authenticated'"); await assert.rejects(bind(),/SERVICE_ROLE_REQUIRED/); await unbound();
      await db.exec("SET fixture.jwt='service_role'; SET fixture.closure='closed'"); await assert.rejects(bind(),/CLOSURE_BLOCKED/); await unbound();
      await db.exec("SET fixture.closure='open'");
    });
    await t.test('legacy physical and remote single-mode signed receipts still bind without a new scope field',async()=>{
      for(const mode of ['ON_SITE','REMOTE']) {
        await reset({plans:[plan(mode)],receipt:[item(mode)],geo:mode==='REMOTE'?{mode:'REMOTE'}:{mode:'STATIONARY',start:{city:'Novi Sad'}},savedMode:mode==='REMOTE'?'REMOTE':'STATIONARY',savedRemote:false,savedHandoff:mode==='REMOTE'?handoff:null,visibleHandoff:mode==='REMOTE'?handoff:null});
        assert.equal((await bind()).result.status,'BOUND_NEED_REVISION');
        assert.equal((await query('SELECT execution_scopes FROM private.work_taxonomy_need_snapshots')).execution_scopes,null);
      }
    });
  } finally {await db.close();}
});

test('manual mixed application does not require a matching profile service or preferred area',async()=>{
 const db=new PGlite();
 try {
  await schema(db);await db.exec(sql);
  const need=id(1),cat=id(10),worker=id(20);
  await db.exec(`CREATE FUNCTION private.taxonomy_handoff_fit_v1(uuid,uuid) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT true$$;
   INSERT INTO public.needs(id,execution_location_mode,category_id,accepts_remote) VALUES ('${need}','STATIONARY','${cat}',true);
   INSERT INTO private.work_taxonomy_categories VALUES ('${cat}','ESTABLISHED');
   INSERT INTO private.work_taxonomy_category_modes VALUES ('${cat}','ON_SITE'),('${cat}','REMOTE');
   INSERT INTO private.work_taxonomy_need_snapshots(need_id,need_revision,category_id,reviewed_by_requester,classification_state,execution_scopes)
     VALUES ('${need}',1,'${cat}',true,'CONFIRMED',ARRAY['ON_SITE','REMOTE']);`);
  await db.exec("CREATE FUNCTION private.taxonomy_need_scope_admitted_v2(uuid,text) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT private.need_signed_execution_scope_v1($1,$2)$$;");
  await db.exec('alter table public.needs add column requester_account_id uuid; create table private.work_taxonomy_need_bindings_v1(need_id uuid,need_revision integer,owner_account_id uuid,category_id uuid,result jsonb)');
  const typed=readFileSync(join(__dirname,'sql','ai13_catalog_structure_v2.candidate.sql'),'utf8');
  await db.exec(typed.slice(typed.indexOf('CREATE FUNCTION private.taxonomy_need_mixed_declared_v2('),typed.indexOf('CREATE FUNCTION private.taxonomy_need_scope_admitted_v2(')));
  const app=candidateSource('application'),start=app.indexOf('CREATE FUNCTION private.application_execution_scopes_v1('),end=app.indexOf('CREATE OR REPLACE FUNCTION private.agreement_exact_location_applicable_v1(');
  assert.ok(start>=0&&end>start);await db.exec(app.slice(start,end));
  const match={responseAllowed:true,dispatchEligible:false,matchingExecutionScopes:[]};
  const options=async(m=match)=>(await db.query('SELECT private.application_execution_scopes_v1($1,$2,$3::jsonb) scopes',[need,worker,JSON.stringify(m)])).rows[0].scopes;
  const apply=(scope,m=match)=>db.query("SELECT private.assert_application_execution_scope_v1($1,$2,'STATIONARY',true,$3,$4::jsonb)",[need,worker,scope,JSON.stringify(m)]);
  assert.deepEqual(await options(),['ON_SITE','REMOTE']);
  assert.equal((await db.query("SELECT private.taxonomy_scope_eligible_v1($1,$2,'REMOTE') eligible",[need,worker])).rows[0].eligible,false);
  await apply('REMOTE');await apply('ON_SITE');
  await assert.rejects(apply(null),/APPLICATION_EXECUTION_SCOPE_REQUIRED/);
  await assert.rejects(apply('BOTH'),/APPLICATION_EXECUTION_SCOPE_REQUIRED/);
  assert.deepEqual(await options({...match,responseAllowed:false}),[]);
  await assert.rejects(apply('REMOTE',{...match,responseAllowed:false}),/APPLICATION_EXECUTION_SCOPE_REQUIRED/);
  await db.exec('CREATE OR REPLACE FUNCTION private.taxonomy_handoff_fit_v1(uuid,uuid) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT false$$;');
  assert.deepEqual(await options(),['ON_SITE','REMOTE'],'a proactive worker handoff/matching failure is not a manual application gate');
  await db.exec('UPDATE public.needs SET revision=2');
  assert.deepEqual(await options(),[]);await assert.rejects(apply('ON_SITE'),/APPLICATION_EXECUTION_SCOPE_REQUIRED/);
  await db.exec('UPDATE public.needs SET revision=1; DELETE FROM private.work_taxonomy_category_modes WHERE execution_scope=\'REMOTE\';');
  assert.deepEqual(await options(),[]);
  for(const role of ['anon','authenticated','service_role']) {
    const grant=await db.query("SELECT has_function_privilege($1,'private.application_execution_scopes_v1(uuid,uuid,jsonb)','EXECUTE') allowed",[role]);
    assert.equal(grant.rows[0].allowed,false);
  }
 } finally {await db.close();}
});


test('scoped agreement location is fail-closed across accepted versions and execution mode',async()=>{
 const db=new PGlite();
 try {
  await schema(db); await db.exec(sql);
  await db.exec(`CREATE TABLE public.agreements(id uuid PRIMARY KEY,need_id uuid,current_version integer NOT NULL);
   CREATE TABLE public.agreement_versions(agreement_id uuid,version integer,terms jsonb,PRIMARY KEY(agreement_id,version));
   CREATE TABLE public.agreement_execution(agreement_id uuid PRIMARY KEY,agreement_version integer,mode text);
   INSERT INTO public.needs(id,execution_location_mode,accepts_remote) VALUES ('${id(1)}','STATIONARY',true);
   INSERT INTO public.agreements VALUES ('${id(2)}','${id(1)}',2);
   INSERT INTO public.agreement_versions VALUES ('${id(2)}',1,'{"executionScope":"ON_SITE"}'),('${id(2)}',2,'{"executionScope":"ON_SITE"}');
   INSERT INTO public.agreement_execution VALUES ('${id(2)}',2,'PHYSICAL');`);
  await db.exec("CREATE FUNCTION private.taxonomy_need_scope_admitted_v2(uuid,text) RETURNS boolean LANGUAGE sql STABLE AS $$SELECT private.need_signed_execution_scope_v1($1,$2)$$;");
  const app=candidateSource('application'),start=app.indexOf('CREATE OR REPLACE FUNCTION private.agreement_exact_location_applicable_v1('),end=app.indexOf('DO $preimage$',start);
  assert.ok(start>=0&&end>start);await db.exec(app.slice(start,end));
  const allowed=async()=> (await db.query('SELECT private.agreement_exact_location_applicable_v1($1) allowed',[id(2)])).rows[0].allowed;
  assert.equal(await allowed(),true);
  await db.exec("UPDATE public.agreement_execution SET mode='REMOTE'");assert.equal(await allowed(),false);
  await db.exec("UPDATE public.agreement_execution SET mode='PHYSICAL',agreement_version=1");assert.equal(await allowed(),false);
  await db.exec("UPDATE public.agreement_execution SET agreement_version=2; UPDATE public.agreement_versions SET terms='{}' WHERE version=2");assert.equal(await allowed(),false);
  await db.exec("UPDATE public.agreement_versions SET terms='{\"executionScope\":\"REMOTE\"}' WHERE version=2");assert.equal(await allowed(),false);
  await db.exec("UPDATE public.agreement_versions SET terms='{\"executionScope\":\"ON_SITE\"}' WHERE version=2");assert.equal(await allowed(),true);
  await db.exec("UPDATE public.agreement_versions SET terms='{}' WHERE version=1");assert.equal(await allowed(),false);
  await db.exec("UPDATE public.needs SET accepts_remote=false; UPDATE public.agreement_versions SET terms='{}'");assert.equal(await allowed(),true,'legacy physical agreement remains readable');
  await db.exec("UPDATE public.agreement_execution SET mode='REMOTE'");assert.equal(await allowed(),false,'legacy remote execution cannot inherit a physical task grant');
  await db.exec("UPDATE public.agreement_execution SET mode='PHYSICAL'; UPDATE public.needs SET execution_location_mode='REMOTE'");assert.equal(await allowed(),false);
  for(const role of ['anon','authenticated','service_role']) assert.equal((await db.query("SELECT has_function_privilege($1,'private.agreement_exact_location_applicable_v1(uuid)','EXECUTE') allowed",[role])).rows[0].allowed,false);
 } finally {await db.close();}
});

test('scoped command readback exposes only caller-owned current snapshot, including legacy absence',async()=>{
 const db=new PGlite();
 try {
  await db.exec(`CREATE SCHEMA private; CREATE SCHEMA auth; CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
   CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT NULLIF(current_setting('fixture.uid',true),'')::uuid $$;
   CREATE FUNCTION private.closure_assert_open(a uuid,b uuid DEFAULT NULL) RETURNS void LANGUAGE plpgsql VOLATILE AS $$ BEGIN IF a IS NULL OR current_setting('fixture.closure',true)='closed' THEN RAISE EXCEPTION 'CLOSURE_BLOCKED'; END IF; END $$;
   CREATE TABLE public.marketplace_responses(id uuid PRIMARY KEY,need_id uuid,worker_account_id uuid,current_version integer,submitted_against_need_revision integer,
    status text,price_rsd integer,price_basis text,covered_slots integer,scope_note text,proposed_start_at timestamptz,proposed_end_at timestamptz);
   CREATE TABLE private.response_application_snapshots(response_id uuid,response_version integer,execution_scope text,PRIMARY KEY(response_id,response_version));
   INSERT INTO public.marketplace_responses VALUES ('${id(1)}','${id(2)}','${id(3)}',2,4,'SUBMITTED',1000,'TOTAL',1,'note',NULL,NULL);
   INSERT INTO private.response_application_snapshots VALUES ('${id(1)}',1,'ON_SITE'),('${id(1)}',2,'REMOTE');
   SET fixture.uid='${id(3)}'; SET fixture.closure='open';`);
  const app=candidateSource('application'),start=app.indexOf('CREATE FUNCTION public.rpc_read_own_application_command_state_v1('),end=app.indexOf('-- Preserve each owned application',start);
  assert.ok(start>=0&&end>start);await db.exec(app.slice(start,end));
  const read=async(need=id(2))=>(await db.query('SELECT public.rpc_read_own_application_command_state_v1($1,$2) result',[id(1),need])).rows[0].result;
  await db.exec('SET ROLE authenticated');
  assert.equal((await read()).execution_scope,'REMOTE');assert.equal((await read()).current_version,2);assert.equal(await read(id(9)),null);
  await db.exec(`SET fixture.uid='${id(8)}'`);assert.equal(await read(),null);
  await db.exec(`SET fixture.uid='${id(3)}'; SET fixture.closure='closed'`);await assert.rejects(read(),/CLOSURE_BLOCKED/);
  await db.exec("SET fixture.uid=''; SET fixture.closure='open'");await assert.rejects(read(),/AUTH_REQUIRED/);
  await db.exec(`RESET ROLE; SET fixture.uid='${id(3)}'; UPDATE public.marketplace_responses SET current_version=3; SET ROLE authenticated`);
  assert.equal((await read()).execution_scope,null,'old or absent snapshot never implies a scope');
  await db.exec('RESET ROLE');
  for(const role of ['anon','service_role']) assert.equal((await db.query("SELECT has_function_privilege($1,'public.rpc_read_own_application_command_state_v1(uuid,uuid)','EXECUTE') allowed",[role])).rows[0].allowed,false);
 } finally {await db.close();}
});


test('mixed application projection patch matrices parse in PostgreSQL and match archived real preimages',async()=>{
 const db=new PGlite();
 try {
  const source=candidateSource('application');
  const snapshot=JSON.parse(readFileSync(join(__dirname,'sql','ai12_ai16_integral_dev_preimage_20261207.json'),'utf8'));
  const crypto=require('node:crypto');
  const counts={candidate_scope:4,agreement_scope_read:4,own_scope_read:2};
  let pairs=0;
  for(const [tag,count] of Object.entries(counts)){
   const block=source.split('DO $'+tag+'$')[1];
   assert.ok(block,'missing guarded patch block '+tag);
   const matrix=block.match(/FROM \(VALUES[\s\S]*?\) v\(sig,[^)]+\) LOOP/);
   assert.ok(matrix,'missing SQL VALUES matrix '+tag);
   // Parse and evaluate the exact SQL literals, not a JS emulation of dollar quoting.
   // Only the projection is isolated; never bypass the production preimage/ACL guards.
   const result=await db.query('SELECT to_jsonb(v) AS patch '+matrix[0].slice(0,-5));
   assert.equal(result.rows.length,count);
   for(const {patch} of result.rows){
    const previous=snapshot.signatures.find(s=>s.signature===patch.sig);
    assert.ok(previous,'missing exact archived preimage '+patch.sig);
    assert.equal(previous.body_md5,patch.hash);
    assert.equal(crypto.createHash('md5').update(previous.definition).digest('hex'),previous.definition_md5);
    if(patch.acl)assert.equal(previous.acl,patch.acl);
    let definition=previous.definition;
    for(const [before,after] of patch.replacements){
     assert.ok(before&&after&&before!==after);
     assert.equal(definition.split(before).length,2,'non-unique anchor '+patch.sig);
     definition=definition.replace(before,after);
     pairs++;
    }
   }
  }
  assert.equal(pairs,25);
 } finally {await db.close();}
});

// Composition proof: execute the real public candidate writers against the
// existing captured R07 marketplace schema and actual typed admission/path
// functions. Auth, capacity lookup and unrelated calendar/dispatch boundaries
// remain explicit fixture substitutes; no hosted RLS/PostGIS claim.
test('WI-23 public scoped submit, receipt recovery and stale resolution preserve signed mode and immutable versions', async()=>{
 const {createPriceFixture}=require('./r07-price-fixture.cjs');
 const {randomUUID}=require('node:crypto');
 const f=await createPriceFixture();
 try {
  const {db}=f;
  await db.exec(f.candidate);
  await db.exec(`ALTER TABLE private.response_application_snapshots ADD COLUMN provider_capacity text, ADD COLUMN provider_capacity_revision integer, ADD COLUMN provider_capacity_category_id uuid, ADD COLUMN execution_scope text CHECK(execution_scope IS NULL OR execution_scope IN ('ON_SITE','REMOTE'));
   CREATE TABLE public.need_requirement_details(need_id uuid PRIMARY KEY,handoff jsonb);
   CREATE TABLE public.access_grants(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),agreement_id uuid,channel text,
     granted_by_account_id uuid,granted_to_account_id uuid,status text,granted_at timestamptz,revoked_at timestamptz,
     expires_at timestamptz,UNIQUE(agreement_id,channel,granted_by_account_id,granted_to_account_id));
   CREATE TABLE private.work_taxonomy_categories(id uuid PRIMARY KEY,parent_id uuid,label text,state text,node_kind text);
   CREATE TABLE private.work_taxonomy_category_modes(category_id uuid,execution_scope text,PRIMARY KEY(category_id,execution_scope));
   CREATE TABLE private.work_taxonomy_need_snapshots(need_id uuid,need_revision integer,category_id uuid,catalog_version bigint,reviewed_by_requester boolean,classification_state text);
   CREATE TABLE private.work_taxonomy_need_bindings_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,need_id uuid,need_revision integer,category_id uuid,catalog_version bigint,result jsonb);
   CREATE TABLE private.work_taxonomy_review_batches_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,purpose text,catalog_version bigint,result jsonb);
   CREATE TABLE private.ai_task_review_commands(review_id uuid,account_id uuid,client_request_id uuid,need_id uuid,need_revision integer,state text);
   CREATE FUNCTION private.taxonomy_handoff_valid_v1(jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$SELECT jsonb_typeof($1)='object' AND $1->'required'='false'::jsonb$$;
   CREATE FUNCTION private.text_has_contact_v1(text) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$SELECT false$$;
   CREATE FUNCTION private.closure_assert_open(uuid) RETURNS void LANGUAGE sql AS $$SELECT null::void$$;
   CREATE FUNCTION private.worker_saved_areas_v1(uuid) RETURNS jsonb LANGUAGE sql AS $$SELECT '[]'::jsonb$$;
   CREATE FUNCTION private.validate_worker_areas_v1(jsonb) RETURNS jsonb LANGUAGE sql AS $$SELECT $1$$;
   CREATE FUNCTION private.provider_service_capacity_snapshot_v1(uuid,uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT jsonb_build_object('categoryId',$2,'capacity','PRIVATE','revision',1)$$;
   CREATE FUNCTION private.stale_response_capacity_v1(uuid,uuid,integer,uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$SELECT private.provider_service_capacity_snapshot_v1($1,$4)$$;
   CREATE FUNCTION private.application_capacity_declare_v1(uuid,uuid,text) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'UNEXPECTED_FIXTURE_CAPACITY_WRITE'; END$$;`);
  const typed=readFileSync(join(__dirname,'sql','ai13_catalog_structure_v2.candidate.sql'),'utf8'), app=candidateSource('application');
  const install=async(src,first,next)=>{const a=src.indexOf(first),b=src.indexOf(next,a+1);assert.ok(a>=0&&b>a);await db.exec(src.slice(a,b));};
  await install(typed,'CREATE FUNCTION private.taxonomy_service_path_witness_v2(','-- Compatibility projection');
  await install(typed,'CREATE FUNCTION private.taxonomy_need_mixed_declared_v2(','CREATE FUNCTION private.taxonomy_scope_fit_v2(');
  await install(app,'CREATE FUNCTION private.application_execution_scopes_v1(','CREATE OR REPLACE FUNCTION private.agreement_exact_location_applicable_v1(');
  await install(app,'CREATE OR REPLACE FUNCTION private.agreement_exact_location_applicable_v1(','DO $preimage$');
  await install(app,'CREATE OR REPLACE FUNCTION public.rpc_select_response(','$definition$;');
  await install(app,'CREATE OR REPLACE FUNCTION private.auto_grant_exact_location_on_agreement()','$definition$;');
  await db.exec('CREATE TRIGGER trg_auto_grant_exact_location_on_agreement AFTER INSERT ON public.agreements FOR EACH ROW EXECUTE FUNCTION private.auto_grant_exact_location_on_agreement()');
  await install(app,'CREATE FUNCTION public.rpc_submit_response_with_scope_v2(','DO $preimage$ DECLARE target regprocedure:=to_regprocedure(\'public.rpc_read_response_submit_result_with_capacity_v1');
  await install(app,'CREATE FUNCTION public.rpc_read_response_submit_result_with_scope_v2(','DO $scope_patch$');
  await install(app,'CREATE FUNCTION public.rpc_resolve_stale_response_with_scope_v2(','DO $scope_patch$');
  const root=id(701),category=id(702),handoff={required:false};
  await db.query("INSERT INTO private.work_taxonomy_categories VALUES($1,NULL,'USKOČI','ESTABLISHED','ROOT'),($2,$1,'Prevod','ESTABLISHED','SERVICE');",[root,category]);
  await db.query("INSERT INTO private.work_taxonomy_category_modes VALUES($1,'ON_SITE'),($1,'REMOTE')",[category]);
  const bind=async(need,rev,modes)=>{
   const review=randomUUID(),request=randomUUID(),items=modes.map(mode=>({categoryId:category,mode,...(mode==='REMOTE'?{handoff}:{})}));
   await db.query('UPDATE public.needs SET category_id=$2,revision=$3 WHERE id=$1',[need,category,rev]);
   await db.query('INSERT INTO public.need_requirement_details VALUES($1,$2) ON CONFLICT(need_id) DO UPDATE SET handoff=excluded.handoff',[need,JSON.stringify(handoff)]);
   await db.query("INSERT INTO private.work_taxonomy_need_snapshots VALUES($1,$2,$3,1,true,'CONFIRMED')",[need,rev,category]);
   await db.query('INSERT INTO private.work_taxonomy_need_bindings_v1 VALUES($1,$2,$3,$4,$5,$6,1,$7)',[f.REQUESTER,request,review,need,rev,category,JSON.stringify({status:'BOUND_NEED_REVISION_V2',executionScopes:modes})]);
   await db.query("INSERT INTO private.work_taxonomy_review_batches_v1 VALUES($1,$2,$3,'NEED_SERVICE',1,$4)",[f.REQUESTER,request,review,JSON.stringify({schema:'CATALOG_REVIEW_BATCH_V2',status:'COMMITTED_V2',items})]);
   await db.query("INSERT INTO private.ai_task_review_commands VALUES($1,$2,$3,$4,$5,'PUBLISHED')",[review,f.REQUESTER,request,need,rev]);
  };
  const need=await f.need('HOURLY'),key=randomUUID();
  await bind(need,1,['ON_SITE','REMOTE']);
  await f.actor(f.WORKER);
  const command=(scope,k=key,rev=1)=>[need,rev,f.PROFILE,2,1200,null,null,'',k,null,1,scope];
  const rpc=(name,args)=>f.value(`SELECT public.${name}(${args.map((_,i)=>'$'+(i+1)).join(',')}) AS value`,args);
  const submit=(scope,k=key,rev=1)=>rpc('rpc_submit_response_with_scope_v2',command(scope,k,rev));
  const read=(scope,k=key,rev=1)=>rpc('rpc_read_response_submit_result_with_scope_v2',command(scope,k,rev));
  const count=()=>f.value('SELECT count(*)::int AS value FROM public.marketplace_responses WHERE need_id=$1',[need]);
  await f.fails(()=>submit(null),'APPLICATION_EXECUTION_SCOPE_REQUIRED');
  assert.equal(await count(),0);
  await db.exec('SET ROLE authenticated');
  const first=await submit('REMOTE');
  assert.equal(first.executionScope,'REMOTE');assert.equal(first.version,1);assert.equal(first.currency,'RSD');assert.equal(first.authoritative,true);
  assert.deepEqual(await read('REMOTE'),{found:true,authoritative:true,result:{...first,idempotentReplay:true}});
  await f.fails(()=>read('ON_SITE'),'IDEMPOTENCY_KEY_REUSED');
  await f.actor(f.FOREIGN);assert.deepEqual(await read('REMOTE'),{found:false,authoritative:true,result:null});
  await db.exec('RESET ROLE');await f.actor(f.WORKER);
  assert.equal(await count(),1);
  await bind(need,2,['ON_SITE','REMOTE']);
  await db.query("UPDATE public.marketplace_responses SET status='STALE_REVIEW_REQUIRED' WHERE id=$1",[first.responseId]);
  // Loss of the current REMOTE handoff must not turn the signed mixed task
  // into an implicit legacy ON_SITE application. Historical ACK still replays.
  await db.query('UPDATE public.need_requirement_details SET handoff=NULL WHERE need_id=$1',[need]);
  assert.deepEqual(await submit('REMOTE'),{...first,idempotentReplay:true});
  const resolveKey=randomUUID();
  const resolve=(scope,action='KEEP',k=resolveKey)=>rpc('rpc_resolve_stale_response_with_scope_v2',[first.responseId,1,2,k,action,null,null,null,null,'',null,null,scope]);
  await f.fails(()=>resolve(null),'APPLICATION_EXECUTION_SCOPE_REQUIRED');
  await f.fails(()=>resolve('REMOTE'),'APPLICATION_EXECUTION_SCOPE_REQUIRED');
  assert.equal(await f.value('SELECT count(*)::int AS value FROM public.marketplace_response_versions WHERE response_id=$1',[first.responseId]),1);
  await db.exec('SET ROLE authenticated');
  const second=await resolve('ON_SITE');
  assert.equal(second.executionScope,'ON_SITE');assert.equal(second.version,2);assert.equal(second.needRevision,2);assert.equal(second.needId,need);
  assert.deepEqual(await resolve('ON_SITE'),{...second,idempotentReplay:true});
  await f.fails(()=>resolve('REMOTE'),'IDEMPOTENCY_KEY_REUSED');
  await db.exec('RESET ROLE');
  assert.deepEqual(await f.rows('SELECT response_version,execution_scope FROM private.response_application_snapshots WHERE response_id=$1 ORDER BY response_version',[first.responseId]),[{response_version:1,execution_scope:'REMOTE'},{response_version:2,execution_scope:'ON_SITE'}]);
  assert.equal(await count(),1);
  await bind(need,3,['ON_SITE','REMOTE']);
  await db.query("UPDATE public.marketplace_responses SET status='STALE_REVIEW_REQUIRED' WHERE id=$1",[first.responseId]);
  const withdrawKey=randomUUID(),withdraw=()=>rpc('rpc_resolve_stale_response_with_scope_v2',[first.responseId,2,3,withdrawKey,'WITHDRAW',null,null,null,null,'',null,null,null]);
  await db.exec('SET ROLE authenticated');
  const withdrawn=await withdraw();assert.equal(withdrawn.status,'WITHDRAWN');assert.equal(withdrawn.version,2);assert.equal(withdrawn.executionScope,undefined);
  assert.deepEqual(await withdraw(),{...withdrawn,idempotentReplay:true});
  await f.fails(()=>submit('ON_SITE',randomUUID(),3),'APPLICATION_WITHDRAWN_FINAL');
  await db.exec('RESET ROLE');
  const legacyNeed=await f.need('HOURLY');await bind(legacyNeed,1,['ON_SITE']);
  const remoteNeed=await f.need('HOURLY');await bind(remoteNeed,1,['REMOTE']);
  await db.query("UPDATE public.needs SET execution_location_mode='REMOTE' WHERE id=$1",[remoteNeed]);
  const newCommand=(n,scope)=>[n,1,f.PROFILE,2,1200,null,null,'',randomUUID(),null,1,scope];
  await db.exec('SET ROLE authenticated');
  const legacyArgs=newCommand(legacyNeed,null),legacy=await rpc('rpc_submit_response_with_scope_v2',legacyArgs);
  assert.equal(legacy.executionScope,undefined);
  assert.deepEqual(await rpc('rpc_read_response_submit_result_with_scope_v2',legacyArgs),{found:true,authoritative:true,result:{...legacy,idempotentReplay:true}});
  await f.fails(()=>rpc('rpc_submit_response_with_scope_v2',newCommand(remoteNeed,'ON_SITE')),'APPLICATION_EXECUTION_SCOPE_INVALID');
  const remote=await rpc('rpc_submit_response_with_scope_v2',newCommand(remoteNeed,'REMOTE'));assert.equal(remote.executionScope,'REMOTE');
  await db.exec('RESET ROLE');
  assert.equal(await f.value('SELECT execution_scope AS value FROM private.response_application_snapshots WHERE response_id=$1',[legacy.responseId]),null);

  // Actual selection writer, accepted immutable terms, execution mode and
  // real location grant trigger/helper, not a simulated Agreement projection.
  const mixedRemote=await f.need('HOURLY'),mixedSite=await f.need('HOURLY');
  for(const n of [mixedRemote,mixedSite])await bind(n,1,['ON_SITE','REMOTE']);
  for(const n of [legacyNeed,remoteNeed,mixedRemote,mixedSite])
   await db.query('INSERT INTO public.need_sensitive(need_id,exact_address) VALUES($1,$2)',[n,'Synthetic fixture address']);
  await f.actor(f.WORKER);await db.exec('SET ROLE authenticated');
  const mixedR=await rpc('rpc_submit_response_with_scope_v2',newCommand(mixedRemote,'REMOTE'));
  const mixedS=await rpc('rpc_submit_response_with_scope_v2',newCommand(mixedSite,'ON_SITE'));
  await db.exec('RESET ROLE');
  const selectionCount=()=>f.value('SELECT count(*)::int AS value FROM public.need_selections');
  const agreementCount=()=>f.value('SELECT count(*)::int AS value FROM public.agreements');
  const remoteKey=randomUUID();
  await db.query('UPDATE public.need_requirement_details SET handoff=NULL WHERE need_id=$1',[mixedRemote]);
  await f.actor(f.REQUESTER);await db.exec('SET ROLE authenticated');
  await f.fails(()=>f.select(mixedRemote,mixedR,remoteKey),'APPLICATION_EXECUTION_SCOPE_REQUIRED');
  await db.exec('RESET ROLE');
  assert.equal(await selectionCount(),0);assert.equal(await agreementCount(),0);
  assert.equal(await f.value('SELECT count(*)::int AS value FROM private.connection_activations'),0);
  assert.equal(await f.value('SELECT count(*)::int AS value FROM public.access_grants'),0);
  await db.query('UPDATE public.need_requirement_details SET handoff=$2 WHERE need_id=$1',[mixedRemote,JSON.stringify(handoff)]);
  for(const [n,response,mode,granted,key] of [[mixedRemote,mixedR,'REMOTE',false,remoteKey],
    [mixedSite,mixedS,'PHYSICAL',true,randomUUID()],[legacyNeed,legacy,'PHYSICAL',true,randomUUID()],
    [remoteNeed,remote,'REMOTE',false,randomUUID()]]) {
   await f.actor(f.FOREIGN);await db.exec('SET ROLE authenticated');
   await f.fails(()=>f.select(n,response,key),'NOT_REQUESTER');
   await f.actor(f.REQUESTER);
   const agreement=await f.select(n,response,key);
   assert.equal(await f.select(n,response,key),agreement);
   await db.exec('RESET ROLE');
   const terms=await f.value('SELECT terms AS value FROM public.agreement_versions WHERE agreement_id=$1 AND version=1',[agreement]);
   assert.equal(terms.executionScope,response.executionScope);assert.equal(terms.response_version,response.version);
   assert.equal(terms.need_revision,response.needRevision);assert.equal(terms.covered_slots,2);
   assert.equal(terms.required_slots,4);assert.equal(terms.priceBasis,'HOURLY');assert.equal(terms.price_rsd,1200);
   assert.equal(terms.providerCapacity.capacity,'PRIVATE');assert.equal(terms.providerCapacity.categoryId,category);
   assert.equal(await f.value('SELECT mode AS value FROM public.agreement_execution WHERE agreement_id=$1',[agreement]),mode);
   assert.equal(await f.value('SELECT private.agreement_exact_location_applicable_v1($1) AS value',[agreement]),granted);
   const grants=await f.rows('SELECT channel,granted_by_account_id,granted_to_account_id,status FROM public.access_grants WHERE agreement_id=$1',[agreement]);
   assert.deepEqual(grants,granted?[{channel:'EXACT_LOCATION',granted_by_account_id:f.REQUESTER,granted_to_account_id:f.WORKER,status:'GRANTED'}]:[]);
   assert.equal(await f.value('SELECT count(*)::int AS value FROM private.selection_commands WHERE agreement_id=$1',[agreement]),1);
   assert.equal(await f.value('SELECT count(*)::int AS value FROM private.connection_activations WHERE agreement_id=$1',[agreement]),1);
  }
  assert.equal(await selectionCount(),4);assert.equal(await agreementCount(),4);
 }finally{await f.db.close();}
});
