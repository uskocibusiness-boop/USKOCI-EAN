'use strict';
// Exact captured DEV functions in disposable PostgreSQL/PGlite. Tables below
// are synthetic contract seams, not a hosted schema, PostGIS, JWT or load proof.
const test=require('node:test'),assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const read=suffix=>fs.readFileSync(path.join(__dirname,'sql','need_expiry_explicit_end_20261207'+suffix),'utf8');
const pre=JSON.parse(read('.preimage.json'));
const block=(source,tag)=>{assert.match(source,/NEED_EXPIRY_SOURCE_ONLY/);const start=source.indexOf('DO $'+tag+'$');assert.ok(start>=0);return source.slice(start);};
const at='2026-12-07T12:00:00+01:00',past='2026-12-07T09:00:00+01:00',future='2026-12-07T15:00:00+01:00',yesterday='2026-12-06T09:00:00+01:00';
const uid=i=>'80000000-0000-4000-8000-'+String(i).padStart(12,'0');
// label, kind, start, end, publication, app deadline, selected, old expired, new expired, admitted
const cases=[
 ['fully flexible','FLEXIBLE',null,null,yesterday,null,false,false,false,true],
 ['flexible start only','FLEXIBLE',past,null,yesterday,null,false,false,false,true],
 ['flexible explicit end','FLEXIBLE',null,past,yesterday,null,false,false,true,false],
 ['remote explicit end','REMOTE_ANYTIME',null,past,yesterday,null,false,false,true,false],
 ['relative future override','TODAY_FLEXIBLE',null,future,yesterday,null,false,true,false,true],
 ['relative past override','WEEK_FLEXIBLE',null,past,past,null,false,false,true,false],
 ['relative naturally expired','TODAY_FLEXIBLE',null,null,yesterday,null,false,true,true,false],
 ['fixed start expired','FIXED_WINDOW',past,null,yesterday,null,false,true,true,false],
 ['fixed range still open','FIXED_WINDOW',past,future,yesterday,null,false,false,false,true],
 ['historic application deadline','FLEXIBLE',null,null,yesterday,past,false,true,true,false],
 ['selected agreement survives','FLEXIBLE',null,past,yesterday,null,true,false,false,false],
 ['unknown kind','UNKNOWN',null,null,yesterday,null,false,false,false,false],
 ['exact cutoff','FLEXIBLE',null,at,yesterday,null,false,false,true,false],
 ['invalid reversed explicit range','FLEXIBLE',future,past,yesterday,null,false,false,false,false],
 ['invalid nonfinite explicit end','REMOTE_ANYTIME',null,'-infinity',yesterday,null,false,false,false,false],
 ['tomorrow relative remains open','TOMORROW_FLEXIBLE',null,null,yesterday,null,false,false,false,true],
];
test('explicit deadline expiry matches admission for valid schedules without touching selected agreements or inventing an end',async()=>{
 const db=new PGlite();
 const forward=block(read('.candidate.sql'),'need_expiry'),rollback=block(read('.rollback.sql'),'expiry_rollback');
 const value=async(q,params=[])=>{const r=await db.query(q,params);assert.equal(r.rows.length,1);return r.rows[0].value;};
 const digest=()=>value("select md5(prosrc) as value from pg_proc where oid='private.expire_lifecycle(timestamptz)'::regprocedure");
 const metadata=()=>value("select to_jsonb(p)-'prosrc' as value from pg_proc p where oid='private.expire_lifecycle(timestamptz)'::regprocedure");
 try{
  await db.exec(`create schema private;
   create table public.needs(id uuid primary key,status text,revision int,urgent boolean,schedule_kind text,starts_at timestamptz,ends_at timestamptz,published_at timestamptz,task_timezone text,response_deadline timestamptz);
   create table public.need_selections(need_id uuid,status text);
   create table public.marketplace_responses(id uuid primary key,need_id uuid,status text,selected_at timestamptz);
   create table public.user_activity_events(id uuid primary key,entity_type text,entity_id uuid);
   create table public.notification_deliveries(id uuid primary key,event_id uuid,state text);
   create table public.dispatch_rounds(need_id uuid,status text,deadline_at timestamptz,stop_reason text);
   create table public.opportunity_deliveries(need_id uuid,status text,expires_at timestamptz);
   create table private.dispatch_schedule(need_id uuid);`);
  for(const name of ['availability_timezone_valid','relative_schedule_end_v5','need_search_time_admitted_v1','expire_lifecycle']){
   const def=pre.functions.find(f=>f.name===name);assert.ok(def);
   await db.exec(def.definition);
   await db.exec('revoke all on function '+def.signature+' from public');
  }
  const original=pre.functions.find(f=>f.name==='expire_lifecycle').body_digest;
  assert.equal(await digest(),original);
  const oldMeta=await metadata();
  await assert.rejects(db.exec(read('.candidate.sql')),/NEED_EXPIRY_SOURCE_ONLY/);
  for(let i=0;i<cases.length;i++){
   const [label,kind,start,end,published,deadline,selected]=cases[i],id=uid(i+1),response=uid(100+i),event=uid(200+i);
   await db.query("insert into public.needs values($1,'PUBLISHED',1,false,$2,$3,$4,$5,'Europe/Belgrade',$6)",[id,kind,start,end,published,deadline]);
   if(selected)await db.query("insert into public.need_selections values($1,'SELECTED')",[id]);
   await db.query("insert into public.marketplace_responses values($1,$2,'SUBMITTED',null)",[response,id]);
   await db.query("insert into public.user_activity_events values($1,'RESPONSE',$2)",[event,response]);
   await db.query("insert into public.notification_deliveries(id,event_id,state) values($1,$2,'QUEUED')",[uid(300+i),event]);
   await db.query("insert into public.dispatch_rounds values($1,'SENT',$2,null)",[id,future]);
   await db.query("insert into public.opportunity_deliveries values($1,'READY',$2)",[id,future]);
   await db.query("insert into private.dispatch_schedule values($1)",[id]);
   assert.equal(await value('select private.need_search_time_admitted_v1($1,$2) as value',[id,at]),cases[i][9],label);
  }
  const run=async expectedIndex=>{
   await db.exec('begin');
   try{
    const result=await value('select private.expire_lifecycle($1) as value',[at]);
    assert.equal(result.needsExpired,cases.filter(c=>c[expectedIndex]).length);
    for(let i=0;i<cases.length;i++){
     const id=uid(i+1),expected=cases[i][expectedIndex],label=cases[i][0];
     assert.equal(await value('select status as value from public.needs where id=$1',[id]),expected?'EXPIRED':'PUBLISHED',label);
     assert.equal(await value('select status as value from public.marketplace_responses where need_id=$1',[id]),expected?'EXPIRED':'SUBMITTED',label);
     assert.equal(await value('select state as value from public.notification_deliveries where event_id=$1',[uid(200+i)]),expected?'EXPIRED':'QUEUED',label);
     assert.equal(await value('select status as value from public.dispatch_rounds where need_id=$1',[id]),expected?'STOPPED':'SENT',label);
     assert.equal(await value('select status as value from public.opportunity_deliveries where need_id=$1',[id]),expected?'EXPIRED':'READY',label);
     assert.equal(await value('select exists(select 1 from private.dispatch_schedule where need_id=$1) as value',[id]),!expected,label);
    }
    assert.equal(await value("select count(*)::int as value from public.need_selections where status='SELECTED'"),1);
    const again=await value('select private.expire_lifecycle($1) as value',[at]);assert.equal(again.needsExpired,0);
   }finally{await db.exec('rollback');}
  };
  await run(7); // Negative control: reproduce actual old behaviour on the same fixture.
  await db.exec(forward);
  assert.equal(await digest(),pre.post_body_digest);assert.deepEqual(await metadata(),oldMeta);
  await assert.rejects(db.exec(forward),/NEED_EXPIRY_PREIMAGE_DRIFT/);
  await run(8);
  await db.exec(rollback);assert.equal(await digest(),original);assert.deepEqual(await metadata(),oldMeta);
  await assert.rejects(db.exec(rollback),/NEED_EXPIRY_PREIMAGE_DRIFT/);
  await run(7);
 }finally{await db.close();}
});
