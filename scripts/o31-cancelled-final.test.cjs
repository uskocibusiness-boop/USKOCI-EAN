'use strict';
// O-31 (owner, 06.12.2026): after a cancelled Dogovor the same worker cannot apply again to that task. The R10 package body is run on
// the release-pinned submit fixture (same stubs as worker-provider-capacity-marketplace). Not hosted Auth, PG17 or Android.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),{randomUUID}=require('node:crypto');
const {createPriceFixture}=require('./r07-price-fixture.cjs');
const load=n=>fs.readFileSync(path.join(__dirname,'sql',n),'utf8');
const source=load('worker_provider_capacity_eligibility_candidate.sql');
const pre=JSON.parse(load('worker_provider_capacity_release_20261130.preimage.json'));
const pkg=load('r10_reseal_package_20261206.sql'),rollback=load('rollback_r10_reseal_package_20261206.sql');
const body=sql=>sql.slice(sql.indexOf('CREATE OR REPLACE FUNCTION'),sql.indexOf('$function$;')+'$function$;'.length);
const cat='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',other='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
async function fixture(){
 const f=await createPriceFixture();try{
 await f.db.exec(f.candidate);
 await f.db.exec(`create schema rls_private;
 create function rls_private.viewer_block_counterparties() returns uuid[] language sql stable as $$select '{}'::uuid[]$$;
 create function private.closure_assert_open(uuid) returns void language plpgsql as $$begin end$$;
 create function private.text_has_contact_v1(text) returns boolean language sql immutable as $$select false$$;
 create function private.worker_saved_areas_v1(uuid) returns jsonb language sql stable as $$select '[]'::jsonb$$;
 create function private.validate_worker_areas_v1(jsonb) returns jsonb language sql immutable as $$select $1$$;
 create table private.fixture_services(account_id uuid,category_id uuid,label text);
 create function private.provider_service_categories_v1(a uuid) returns table(category_id uuid,label text) language sql stable as $$select category_id,label from private.fixture_services where account_id=a$$;
 create function private.provider_capacity_actor_v1() returns uuid language sql stable as $$select auth.uid()$$;
 create table private.provider_capacity_declarations_v1(account_id uuid not null, revision int not null check(revision>0), capacity text not null check(capacity in ('PRIVATE','BUSINESS')),client_request_id uuid not null,declared_at timestamptz not null default clock_timestamp(),category_id uuid,previous_revision int check(previous_revision>=0 and previous_revision<revision),declaration_scope text not null default 'PROFILE' check(declaration_scope in ('PROFILE','APPLICATION')),primary key(account_id,revision),unique(account_id,client_request_id));
 alter table private.response_application_snapshots add column provider_capacity text check(provider_capacity in ('PRIVATE','BUSINESS')),add column provider_capacity_revision int,add column provider_capacity_category_id uuid;
 `);
 const sigs=['public.rpc_submit_response(','public.rpc_read_response_submit_result(','private.provider_service_capacity_snapshot_v1(','public.rpc_list_my_service_capacity_v1(','public.rpc_select_response(','public.rpc_resolve_stale_response_after_need_edit(','public.rpc_list_need_candidates(','public.rpc_list_need_candidates_page('];
 for(const prefix of sigs){const fn=pre.functions.find(x=>x.signature.startsWith(prefix));assert.ok(fn,prefix);await f.db.exec(fn.definition);assert.equal(await f.value('select md5(prosrc) as value from pg_proc where oid=to_regprocedure($1)',[fn.signature]),fn.body_md5);}
 await f.db.exec(source);
 const need=async(category=cat,basis='TOTAL')=>{const n=await f.need(basis,1200,2);await f.db.query('update public.needs set category_id=$2 where id=$1',[n,category]);return n;};
 const submit=(n,capacity,revision,key=randomUUID(),needRev=1)=>f.value("select public.rpc_submit_response_with_capacity_v1($1,$2,$3,2,1200,null,null,'',$4,$5,$6) as value",[n,needRev,f.PROFILE,key,capacity,revision]);
 const read=(n,capacity,revision,key,needRev=1)=>f.value("select public.rpc_read_response_submit_result_with_capacity_v1($1,$2,$3,2,1200,null,null,'',$4,$5,$6) as value",[n,needRev,f.PROFILE,key,capacity,revision]);
 const stale=async(n,r,category=cat)=>{await f.db.query('update public.needs set revision=revision+1,category_id=$2 where id=$1',[n,category]);await f.db.query("update public.marketplace_responses set status='STALE_REVIEW_REQUIRED' where id=$1",[r.responseId]);};
 const resolve=(r,needRev,action,capacity,revision,key=randomUUID())=>f.value("select public.rpc_resolve_stale_response_after_need_edit($1,$2,$3,$4,$5,null,null,null,null,'',$6,$7) as value",[r.responseId,r.version,needRev,key,action,capacity,revision]);
 const snapshot=r=>f.value('select jsonb_build_object(\'capacity\',provider_capacity,\'revision\',provider_capacity_revision,\'categoryId\',provider_capacity_category_id) as value from private.response_application_snapshots where response_id=$1 and response_version=$2',[r.responseId,r.version]);
 await f.actor(f.WORKER);return {...f,need,submit,read,stale,resolve,snapshot};
 }catch(e){await f.db.close();throw e;}
}

async function cancelled(f,n,r){
 await f.actor(f.REQUESTER);const agreement=await f.select(n,r);assert.ok(agreement);
 // What rpc_cancel_agreement does on DEV: the Dogovor is CANCELLED and its application returns to NOT_SELECTED.
 await f.db.query("update public.agreements set status='CANCELLED' where id=$1",[agreement]);
 await f.db.query("update public.marketplace_responses set status='NOT_SELECTED', selected_at=null where id=$1",[r.responseId]);
 await f.db.query("update public.need_selections set status='CANCELLED' where need_id=$1",[n]);
 await f.db.query("update public.needs set status='SELECTION' where id=$1",[n]);
 await f.actor(f.WORKER);
}
test('O-31 preimage: after a cancelled Dogovor the worker could apply again (the defect)',async()=>{
 const f=await fixture();try{
 const n=await f.need();const r=await f.submit(n,'PRIVATE',0);await cancelled(f,n,r);
 const again=await f.submit(n,'PRIVATE',0);assert.ok(again.responseId&&again.responseId!==r.responseId);
 }finally{await f.db.close();}
});
test('O-31 package: a cancelled Dogovor is final; nothing is written; a replay still returns',async()=>{
 const f=await fixture();try{
 await f.db.exec(body(pkg));
 const n=await f.need();const key=randomUUID();const r=await f.submit(n,'PRIVATE',0,key);await cancelled(f,n,r);
 const before=await f.value('select count(*)::int as value from public.marketplace_responses');
 await assert.rejects(f.submit(n,'PRIVATE',0),e=>e.message==='AGREEMENT_CANCELLED_FINAL'&&e.code==='P0001'&&e.hint==='Saradnja na ovom zadatku je otkazana. Ponovna prijava nije moguća.');
 assert.equal(await f.value('select count(*)::int as value from public.marketplace_responses'),before,'no write');
 assert.equal((await f.submit(n,'PRIVATE',0,key)).idempotentReplay,true,'the earlier command replays');
 // Another task and another worker are untouched.
 const other=await f.need();assert.ok((await f.submit(other,'PRIVATE',0)).responseId);
 }finally{await f.db.close();}
});
test('O-31 package text: preflight/postflight md5, closed gates, ACL; rollback restores the preimage',()=>{
 assert.match(pkg,/IS DISTINCT FROM '2b4abd27fb54f2d5e62a213552dd142c'/);
 assert.match(pkg,/IS DISTINCT FROM 'e1ac627583fc7492bb520b894f9291c7'/);
 assert.match(pkg,/retention_ai_source_ready\(\)/);
 assert.doesNotMatch(pkg,/GRANT|REVOKE|CREATE TRIGGER|ALTER TABLE/i);
 const preimage=load('o31_submit_dev_preimage_20261206.sql').split('\n').slice(1).join('\n');
 assert.equal(body(rollback),preimage.replace(/\$function\$\n$/,'$function$;'));
 assert.match(rollback,/R10_ROLLBACK_UNEXPECTED_LIVE_BODY/);
});
test('O-31 client: the refusal is said in the owner\'s words, only with its exact SQLSTATE', () => {
 const client=fs.readFileSync(path.join(__dirname,'..','src/data/applicationSelectionClientService.ts'),'utf8');
 assert.match(client,/AGREEMENT_CANCELLED_FINAL: 'Saradnja na ovom zadatku je otkazana\. Ponovna prijava nije moguća\.'/);
 assert.match(client,/AGREEMENT_CANCELLED_FINAL: 'P0001'/);
});
