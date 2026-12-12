'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const dir=path.join(__dirname,'lab/distribution-optimization-20261211');
const read=name=>fs.readFileSync(path.join(dir,name),'utf8');
const captured=JSON.parse(read('lab-dependencies.json'));
const byName=name=>{const result=captured.functions.filter(v=>v.name===name);assert.equal(result.length,1,name);return result[0].definition;};
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const NEED=id(1),OWNER=id(2),WORKER=id(3),PROFILE=id(4),ABSENT=id(5);
async function fixture(){
 const db=new PGlite();
 try{
  await db.exec(read('fixture.sql'));
  for(const name of ['account_lineage','account_visibility_world','accounts_same_world','safety_pair_blocked','identity_admitted',
   'availability_timezone_valid','relative_schedule_end_v5','need_relative_schedule_end_v1','need_time_open_v1',
   'need_search_time_admitted_v1','worker_calendar_conflict','worker_need_time_tier_v1','effective_radius_km','haversine_km',
   'worker_region_districts_v1','rs_district_at_v1','worker_area_fit_v1','worker_saved_areas_v1','worker_need_geo_area_v1'])
   await db.exec(byName(name));
  await db.exec(read('parity-aliases.sql'));
  await db.exec(`CREATE OR REPLACE FUNCTION private.taxonomy_scope_fit_before_m02(p_need_id uuid,p_worker_account_id uuid,p_scope text) RETURNS text LANGUAGE sql STABLE AS $$
    SELECT CASE $3 WHEN 'ON_SITE' THEN on_tier ELSE remote_tier END FROM private.fixture_taxonomy WHERE account_id=$2$$;`);
  await db.exec(read('definitions.sql'));
  const batch=read('optimized-batch.sql');await db.exec(batch.slice(batch.indexOf('CREATE OR REPLACE FUNCTION private.worker_need_fit_batch_v1(')));
  await db.exec(`INSERT INTO public.needs VALUES('${NEED}','${OWNER}','STATIONARY',false,now()-interval '1 hour',1,
   NULL,NULL,'FLEXIBLE','Europe/Belgrade','RS','Mesto',44,20);
   INSERT INTO public.app_profiles VALUES('${PROFILE}','${WORKER}','WORKER','ACTIVE',15,now()-interval '2 days',4.5);
   INSERT INTO public.worker_match_preferences VALUES('${PROFILE}',true,'Europe/Belgrade',44,20);
   INSERT INTO private.fixture_taxonomy VALUES('${WORKER}','EXACT','NO_SAFE_MATCH');
   INSERT INTO private.locality_boundaries_v1 VALUES('osm:relation:1','RS','[19.9,43.9,20.1,44.1]');
   INSERT INTO private.rs_district_boundary VALUES('RS-05','[19,43,21,45]');`);
  return db;
 }catch(error){await db.close();throw error;}
}
async function compare(db,label,nid=NEED,pid=PROFILE){
 const rows=(await db.query(`SELECT first_refusal,private.worker_need_fit_before_m02($1,$2,first_refusal) old_fit,
  private.worker_need_fit_v1($1,$2,first_refusal) new_fit FROM(VALUES(false),(true))v(first_refusal)`,[nid,pid])).rows;
 for(const row of rows)assert.deepEqual(row.new_fit,row.old_fit,`${label}, first refusal=${row.first_refusal}`);
 const time=(await db.query(`SELECT private.worker_need_time_before_m02opt($1,$2) old_time,
  private.worker_need_time_tier_v1($1,$2) new_time`,[nid,pid])).rows[0];
 assert.equal(time.new_time,time.old_time,`${label}, exact native time body`);
}
async function area(db,areas){
 await db.exec('DELETE FROM private.worker_ai_saves;DELETE FROM private.worker_ai_reviews;');
 if(areas===null)return;
 await db.query('INSERT INTO private.worker_ai_reviews VALUES($1,$2,$3)',[id(9),WORKER,{profile:{workAreas:areas}}]);
 await db.query('INSERT INTO private.worker_ai_saves VALUES($1,$2,now())',[WORKER,id(9)]);
}
test('M02 optimized batch keeps exact original scalar fit across scopes, actual geography, first refusals, world, block and identity',async()=>{
 const db=await fixture();try{
  let checked=0;
  for(const mode of ['STATIONARY','REMOTE'])for(const scopes of [
   ['EXACT','NO_SAFE_MATCH'],['NO_SAFE_MATCH','EXACT'],['INHERITED_STANDARD','EXACT'],['NO_SAFE_MATCH','NO_SAFE_MATCH']
  ])for(const distance of [0,10])for(const condition of ['normal','blocked','world','identity','draft','own','combined','missing_point']){
   await db.query('UPDATE public.needs SET execution_location_mode=$1,requester_account_id=$2,verified_identity_required=$3',
    [mode,condition==='own'?WORKER:OWNER,condition==='identity'||condition==='combined']);
   await db.query('UPDATE public.app_profiles SET profile_status=$1',[condition==='draft'?'DRAFT':'ACTIVE']);
   await db.query('UPDATE public.worker_match_preferences SET approximate_lat=$1',[condition==='missing_point'?null:44+distance]);
   await db.query('UPDATE private.fixture_taxonomy SET on_tier=$1,remote_tier=$2',scopes);
   await db.exec('DELETE FROM private.account_blocks;DELETE FROM private.account_lineage_v5;');
   if(condition==='blocked'||condition==='combined')await db.query('INSERT INTO private.account_blocks VALUES($1,$2,true)',[OWNER,WORKER]);
   if(condition==='world'||condition==='combined')await db.query("INSERT INTO private.account_lineage_v5 VALUES($1,'OWNER_PERSONAL')",[WORKER]);
   await compare(db,JSON.stringify({mode,scopes,distance,condition}));checked++;
  }
  assert.equal(checked,128);
  await compare(db,'missing need',ABSENT);await compare(db,'missing profile',NEED,ABSENT);
  await db.exec("UPDATE public.app_profiles SET kind='REQUESTER'");await compare(db,'not a worker');
 }finally{await db.close();}
});
test('M02 precomputed time context preserves actual calendar union, point boundaries, relative deadlines, invalid and unbounded terms',async()=>{
 const db=await fixture();try{
  const cases=[
   ['unbounded','FLEXIBLE',null,null,'now()',1],
   ['remote anytime','REMOTE_ANYTIME',null,null,'now()',1],
   ['unbounded later start','FLEXIBLE',"now()+interval '2 hours'",null,'now()',2],
   ['fixed future point','FIXED_WINDOW',"now()+interval '2 hours'",null,'now()',2],
   ['fixed future window','FIXED_WINDOW',"now()+interval '2 hours'","now()+interval '4 hours'",'now()',2],
   ['fixed past point','FIXED_WINDOW',"now()-interval '2 hours'",null,'now()',null],
   ['fixed no start','FIXED_WINDOW',null,"now()+interval '4 hours'",'now()',null],
   ['deadline','FLEXIBLE',null,"now()+interval '4 hours'",'now()',2],
   ['expired','FLEXIBLE',null,"now()-interval '1 hour'",'now()',null],
   ['reversed','FLEXIBLE',"now()+interval '5 hours'","now()+interval '4 hours'",'now()',null],
   ['infinite','FLEXIBLE',"'infinity'::timestamptz",null,'now()',null],
   ['today','TODAY_FLEXIBLE',null,null,'now()',2],
   ['tomorrow','TOMORROW_FLEXIBLE',null,null,'now()',2],
   ['week','WEEK_FLEXIBLE',null,null,'now()',2],
   ['relative missing publication','TODAY_FLEXIBLE',null,null,'NULL',null],
   ['relative infinite publication','WEEK_FLEXIBLE',null,null,"'infinity'::timestamptz",null],
   ['relative expired','TODAY_FLEXIBLE',null,null,"now()-interval '3 days'",null],
   ['unknown','UNKNOWN',null,null,'now()',null]
  ];
  for(const [label,kind,starts,ends,published,expected]of cases)for(const zone of ['Europe/Belgrade','UTC','invalid/zone']){
   await db.exec(`UPDATE public.needs SET schedule_kind='${kind}',starts_at=${starts??'NULL'},ends_at=${ends??'NULL'},published_at=${published},task_timezone='${zone}';DELETE FROM private.worker_calendar_events;`);
   await compare(db,`${label}/${zone}`);
   const row=(await db.query(`SELECT private.worker_need_time_tier_v1($1,$2) tier`,[NEED,PROFILE])).rows[0];
   assert.equal(row.tier,expected,`${label}/${zone} independent expected tier`);
  }
  for(const kind of ['FIXED_WINDOW','FLEXIBLE']){
   await db.exec(`UPDATE public.needs SET schedule_kind='${kind}',starts_at='2035-01-01 10:00+00',ends_at='2035-01-01 14:00+00',published_at=now(),task_timezone='UTC';`);
   const slots=[
    ['end touches start',[['2035-01-01 08:00+00','2035-01-01 10:00+00']],2],
    ['start touches end',[['2035-01-01 14:00+00','2035-01-01 16:00+00']],2],
    ['partial conflict',[['2035-01-01 10:00+00','2035-01-01 12:00+00']],kind==='FIXED_WINDOW'?null:2],
    ['full union',[['2035-01-01 10:00+00','2035-01-01 12:00+00'],['2035-01-01 12:00+00','2035-01-01 14:00+00']],null],
    ['union with gap',[['2035-01-01 10:00+00','2035-01-01 11:00+00'],['2035-01-01 12:00+00','2035-01-01 14:00+00']],kind==='FIXED_WINDOW'?null:2]
   ];
   for(const [label,events,expected]of slots){
    await db.exec('DELETE FROM private.worker_calendar_events');
    for(let i=0;i<events.length;i++)await db.query('INSERT INTO private.worker_calendar_events VALUES($1,$2,$3,$4,$5,$6)',[id(20+i),id(40+i),PROFILE,'BLOCKING',...events[i]]);
    await compare(db,`${kind}/${label}`);
    assert.equal((await db.query('SELECT private.worker_need_time_tier_v1($1,$2) tier',[NEED,PROFILE])).rows[0].tier,expected);
   }
  }
  await db.exec("UPDATE public.needs SET schedule_kind='FIXED_WINDOW',starts_at='2035-01-01 10:00+00',ends_at=NULL;DELETE FROM private.worker_calendar_events;");
  await db.query('INSERT INTO private.worker_calendar_events VALUES($1,$2,$3,$4,$5,$6)',[id(20),id(40),PROFILE,'BLOCKING','2035-01-01 10:00+00','2035-01-01 11:00+00']);
  await compare(db,'point at blocking start');assert.equal((await db.query('SELECT private.worker_need_time_tier_v1($1,$2) tier',[NEED,PROFILE])).rows[0].tier,null);
  await db.exec("UPDATE private.worker_calendar_events SET starts_at='2035-01-01 09:00+00',ends_at='2035-01-01 10:00+00'");
  await compare(db,'point at blocking end');assert.equal((await db.query('SELECT private.worker_need_time_tier_v1($1,$2) tier',[NEED,PROFILE])).rows[0].tier,2);
 }finally{await db.close();}
});
test('M02 geography input acquisition retains saved review ordering, CITY exact point, AREA_BASED serviceArea, absent point and other area semantics',async()=>{
 const db=await fixture();try{
  const point=(slot,lat,lng)=>({slot,latitudeE6:lat*1e6,longitudeE6:lng*1e6});
  await db.query('INSERT INTO public.need_sensitive VALUES($1,$2)',[NEED,{value:{points:[point('start',44,20)],binding:{geography:{}}}}]);
  await db.exec('UPDATE public.needs SET approximate_lat=46,approximate_lng=22');
  const cases=[[],[{kind:'CITY',sourceRef:'osm:relation:1'}],[{kind:'CITY',sourceRef:'osm:relation:404'}],
   [{kind:'COUNTRY'}],[{kind:'RADIUS',latitude:46,longitude:22,radiusKm:1}],
   [{kind:'REGION',sourceRef:'region:RS-BACKA'}],
   [{kind:'CITY',sourceRef:'osm:relation:404'},{kind:'COUNTRY'}]];
  for(const mode of ['STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED','REMOTE'])for(const areas of cases){
   await area(db,areas);await db.query('UPDATE public.needs SET execution_location_mode=$1',[mode]);
   await compare(db,JSON.stringify({mode,areas}));
  }
  await area(db,[{kind:'CITY',sourceRef:'osm:relation:1'}]);
  await db.exec("UPDATE public.needs SET execution_location_mode='STATIONARY'");
  assert.equal((await db.query('SELECT(private.worker_need_fit_v1($1,$2,false)->>\'matches\')::boolean value',[NEED,PROFILE])).rows[0].value,true,'CITY uses exact private point rather than public approximation');
  await db.exec("UPDATE public.needs SET execution_location_mode='AREA_BASED'");
  await db.query('UPDATE public.need_sensitive SET resolved_location=$1',[{value:{points:[point('start',44,20),point('serviceArea',46,22)],binding:{geography:{serviceArea:{}}}}}]);
  await compare(db,'declared serviceArea takes precedence');
  assert.equal((await db.query('SELECT(private.worker_need_fit_v1($1,$2,false)->>\'matches\')::boolean value',[NEED,PROFILE])).rows[0].value,false);
  await db.query('UPDATE public.need_sensitive SET resolved_location=$1',[{value:{points:[point('start',44,20)],binding:{geography:{serviceArea:{}}}}}]);
  await compare(db,'declared missing serviceArea cannot fall back');
  assert.equal((await db.query('SELECT(private.worker_need_fit_v1($1,$2,false)->>\'matches\')::boolean value',[NEED,PROFILE])).rows[0].value,false);
  await db.exec('DELETE FROM public.need_sensitive');await compare(db,'no private point');
  await area(db,[]);
  await db.query('INSERT INTO private.worker_ai_reviews VALUES($1,$2,$3)',[id(10),WORKER,{profile:{workAreas:[{kind:'COUNTRY'}]}}]);
  await db.query('INSERT INTO private.worker_ai_saves VALUES($1,$2,now()+interval\'1 minute\')',[WORKER,id(10)]);
  await compare(db,'latest saved review wins');
 }finally{await db.close();}
});
test('M02 optimization retains dispatch clocks, response suppression and private-only helper ACLs',async()=>{
 const db=await fixture();try{
  const current=async()=>(await db.query('SELECT dispatch_current FROM private.worker_need_fit_batch_v1($1,NULL)',[NEED])).rows[0]?.dispatch_current;
  assert.equal(await current(),true);
  await db.exec('UPDATE public.worker_match_preferences SET proactive_notifications=false');assert.equal(await current(),false);
  await db.exec('UPDATE public.worker_match_preferences SET proactive_notifications=true');
  await db.exec(`INSERT INTO public.marketplace_responses VALUES('${ABSENT}','${NEED}','${WORKER}','WITHDRAWN',now(),0,'OFFER')`);
  assert.equal(await current(),false);await db.exec('DELETE FROM public.marketplace_responses');
  await db.exec(`INSERT INTO public.opportunity_deliveries(worker_account_id,need_id,need_revision) VALUES('${WORKER}','${NEED}',1)`);
  assert.equal(await current(),false);await db.exec('DELETE FROM public.opportunity_deliveries');
  await db.exec('UPDATE public.app_profiles SET worker_dispatch_eligible_since=(SELECT published_at FROM public.needs)');assert.equal(await current(),false);
  const acl=(await db.query(`SELECT has_function_privilege('anon','private.worker_need_time_context_v1(public.needs,timestamptz)','EXECUTE') a,
   has_function_privilege('authenticated','private.worker_need_time_tier_inputs_v1(uuid,text,jsonb)','EXECUTE') b,
   has_function_privilege('service_role','private.worker_need_geo_area_inputs_v1(public.needs,public.app_profiles,jsonb,numeric,numeric,numeric,numeric)','EXECUTE') c`)).rows[0];
  assert.deepEqual(acl,{a:false,b:false,c:false});
 }finally{await db.close();}
});
test('M02 native component runner consumes results and whole-fit EXPLAIN executes the actual generated SQL body',async()=>{
 const db=await fixture();try{
  await db.exec('BEGIN');
  await db.exec("UPDATE public.needs SET id=md5('m02-bench-need')::uuid");
  await db.exec(read('component-measurement.sql'));
  await db.exec(read('optimized-components.sql'));
  await db.exec(read('whole-fit-explain.sql'));
  const rows=(await db.query('SELECT phase,component,checksum FROM m02_component_results ORDER BY ordinal')).rows;
  assert.equal(rows.length,11);
  for(const [before,after]of [['time','timeInputs'],['world','worldInputs'],['geography','geographyInputs']])
   assert.deepEqual(rows.find(r=>r.component===before).checksum,rows.find(r=>r.component===after).checksum,`consumed ${before} result`);
  for(const row of rows.filter(r=>r.component==='fullBatch'))assert.deepEqual(row.checksum,{rows:1,eligible:1});
  const plan=(await db.query('SELECT plan FROM m02_whole_fit_plan')).rows[0].plan;
  assert.ok(Array.isArray(plan)&&plan[0].Plan,'Actual generated query must parse and execute through EXPLAIN ANALYZE');
  await db.exec('ROLLBACK');
 }finally{await db.close();}
});
