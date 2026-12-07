import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url),'utf8');
test('application list never shows persistent service-add actions',()=>{
 assert.doesNotMatch(read('src/ui/v2/MyApplicationsPresentation.tsx'),/props\.onService|Usluga u radnom profilu/);
 assert.doesNotMatch(read('src/app/(app)/moje-prijave.tsx'),/onService=|\/profil\/usluga-iz-prijave/);
});

test('receipt is the only live entry and the optional offer disappears',()=>{
 const route=read('src/app/(app)/prilike/[id]/prijava.tsx'),offer=read('src/ui/workerProfile/ApplicationServiceOffer.tsx');
 assert.match(route,/afterConfirmation=\{data.receipt && pending\?\.result\?\.ok/);
 assert.match(route,/receiptOnly/);
 // Passive confirmed offers stay hidden; explicit success remains until dismissal.
 // Actual lifecycle is covered by the registered UX and WI-23 React suites.
 assert.match(offer,/receiptOnly && \(dismissed \|\| \(!owner\.explicitAddition && \(confirmed/);
 assert.match(offer,/label=\{confirmed\?'U redu':'Ne sada'\}/);
 assert.match(offer,/owner\.dismissed = true; renderDismiss\(v => v \+ 1\); onDismiss\?\.\(\)/);
 assert.match(offer,/Dodajte uslugu u radni profil/);
});
test('application addition is signed from owned exact current declaration, not a new classification',()=>{
 const sql=read('scripts/sql/worker_provider_capacity_interview_candidate.sql');
 assert.match(sql,/snap.response_version=app.current_version/);
 assert.match(sql,/d.revision=snap.provider_capacity_revision/);
 assert.match(sql,/doc:=private.worker_provider_capacity_review_v1\(aid,cid,doc\)/);
 assert.match(sql,/IF NOT p_prepare THEN RETURN result\|\|jsonb_build_object\('state','NONE'\)/);
});

test('receipt offer is invalidated on blur and explicit dismissal', () => {
 const route=read('src/app/(app)/prilike/[id]/prijava.tsx');
 const offer=read('src/ui/workerProfile/ApplicationServiceOffer.tsx');
 assert.match(route,/session\.offerReceiptId = null; if \(session\.pending\) session\.pending\.offerEligible = false/);
 assert.match(route,/session\.offerReceiptId === data\.receipt\.prijavaId/);
 assert.match(offer,/receiptOnly && owner\.dismissed/);
 assert.match(offer,/owner\.dismissed = true/);
});


test('receipt version is carried by the UI, RPC, signed marker and final Save guard',()=>{
 const route=read('src/app/(app)/prilike/[id]/prijava.tsx'),client=read('src/data/applicationServiceClientService.ts');
 const sql=read('scripts/sql/worker_provider_capacity_interview_candidate.sql');
 assert.match(route,/session\.offerReceiptVersion === data\.receipt\.verzija/);
 assert.match(route,/applicationVersion:data\.receipt\.verzija/);
 assert.match(client,/p_expected_application_version: input\.applicationVersion/);
 assert.match(client,/row\.applicationVersion !== input\.applicationVersion/);
 assert.match(client,/APPLICATION_SERVICE:\$\{input\.applicationId\.toLowerCase\(\)\}:\$\{input\.applicationVersion\}/);
 assert.match(sql,/application\.current_version IS DISTINCT FROM p_expected_application_version/);
 assert.match(sql,/p->>'reason'='APPLICATION_SERVICE:'\|\|app\.id::text\|\|':'\|\|app\.current_version::text/);
 const save=sql.split('CREATE OR REPLACE FUNCTION public.rpc_save_worker_ai_review(')[1];
 assert.ok(save.indexOf('v_marker:=')<save.indexOf('insert into public.app_profiles'));
 assert.match(save,/WHERE plan->>'reason'=v_marker/);
 assert.equal((sql.match(/APPLICATION_SERVICE_RESERVED_PLAN/g)||[]).length,2);
});


test('application shortcut locks the existing session and Need/Response before open can lock Profile',()=>{
 const sql=read('scripts/sql/worker_provider_capacity_interview_candidate.sql');
 const rpc=sql.split('CREATE FUNCTION public.rpc_worker_service_from_application(')[1];
 const open=rpc.indexOf('doc:=public.rpc_open_worker_ai(application.id)');
 const advisory=rpc.indexOf("'worker-ai-open:'||aid::text");
 const session=rpc.indexOf('open_request_id=application.id FOR UPDATE;',advisory);
 const need=rpc.indexOf('WHERE id=application.need_id FOR SHARE;',session);
 const response=rpc.indexOf('worker_profile_id=p_worker_profile_id FOR SHARE;',need);
 const profile=rpc.indexOf('account_id=aid FOR UPDATE;',open);
 assert.ok(advisory>=0&&advisory<session&&session<need&&need<response&&response<open&&open<profile);
});


test('mixed optional service prepare binds the displayed identity before server draft creation',()=>{
 const client=read('src/data/applicationServiceClientService.ts'),sql=read('scripts/sql/need_mixed_execution_profile_offer_candidate.sql');
 assert.match(client,/p_expected_category_id:prepare\?identity!\.categoryId:null,p_expected_service_label:prepare\?identity!\.service:null/);
 const rpc=sql.split('CREATE FUNCTION public.rpc_worker_service_from_application(')[1];
 assert.ok(rpc.indexOf('task.category_id IS DISTINCT FROM p_expected_category_id')<rpc.indexOf('doc:=public.rpc_open_worker_ai(application.id)'));
 assert.equal((rpc.match(/plan->>'categoryLabel' IS DISTINCT FROM p_expected_service_label/g)||[]).length,2);
 assert.match(rpc,/p_prepare,NULL::text\[\],NULL::text,NULL::integer,NULL::uuid,NULL::text/);
 assert.match(sql,/NEED_MIXED_EXECUTION_SOURCE_ONLY/);
});
