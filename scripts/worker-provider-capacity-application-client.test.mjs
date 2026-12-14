import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
const requireTypeScript=()=>createRequire(import.meta.url)('typescript');
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url),'utf8');
test('application declaration is exact and is preserved by durable journal and readback',()=>{
 const c=read('src/data/applicationSelectionClientService.ts'),j=read('src/data/applicationCommandJournal.ts');
 assert.match(c,/p_provider_capacity: k.providerCapacity \?\? null/);
 assert.match(c,/p_expected_capacity_revision: k.providerCapacityRevision \?\? null/);
 assert.match(c,/p_execution_scope: k.executionScope \?\? null/);
 assert.match(c,/rpc_read_response_submit_result_with_scope_v2/);
 assert.match(c,/cap.capacity !== k.providerCapacity/);
 assert.match(j,/old.record.command.providerCapacity !== next.command.providerCapacity/);
});
test('composer asks only for missing authoritative declaration, no selection by default',()=>{
 const route=read('src/app/(app)/prilike/[id]/prijava.tsx'),ui=read('src/ui/v2/ApplicationComposerPresentation.tsx');
 assert.match(route,/askProviderCapacity=\{data.capacity\?\.capacity === 'UNKNOWN'\}/);
 assert.match(route,/reconcileApplicationCapacityDraft\(lease.current.draft, capacity, need.revizija\)/);
 assert.match(route,/draft.capacityDeclarationRevision === 0/);
 assert.match(ui,/askProviderCapacity && !draft.providerCapacity/);
});

test('profile-derived capacity is never converted into implicit application consent',()=>{
 const tsSource=read('src/data/applicationComposerDraftMemory.ts');
 const ts= requireTypeScript();
 const compiled=ts.transpileModule(tsSource,{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText;
 const mod={exports:{}};new Function('module','exports',compiled)(mod,mod.exports);
 const {reconcileApplicationCapacityDraft:reconcile}=mod.exports;
 const base={price:'1000',people:'1',note:'',start:null,end:null};
 const unknown={categoryId:'a',capacity:'UNKNOWN',revision:0};
 const known={categoryId:'a',capacity:'BUSINESS',revision:4};
 const saved=reconcile(base,known,7);
 assert.equal(saved.capacityDeclarationRevision,4);
 assert.equal(reconcile(saved,unknown,7).providerCapacity,undefined);
 const explicit={...reconcile(base,unknown,7),providerCapacity:'PRIVATE',capacityDeclarationRevision:0};
 assert.equal(reconcile(explicit,unknown,7).providerCapacity,'PRIVATE');
 assert.equal(reconcile(explicit,unknown,8).providerCapacity,undefined);
 assert.equal(reconcile(explicit,{...unknown,categoryId:'b'},7).providerCapacity,undefined);
 assert.equal(reconcile(reconcile(explicit,known,7),unknown,7).providerCapacity,undefined);
});

test('mixed execution draft is tied to server options and exact need revision',()=>{
 const ts=requireTypeScript(), compiled=ts.transpileModule(read('src/data/applicationComposerDraftMemory.ts'),{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText;
 const mod={exports:{}};new Function('module','exports',compiled)(mod,mod.exports);
 const reconcile=mod.exports.reconcileApplicationExecutionDraft,base={price:'1000',people:'1',note:'',start:null,end:null};
 assert.equal(reconcile(base,['REMOTE'],3).executionScope,'REMOTE');
 assert.equal(reconcile(base,['ON_SITE','REMOTE'],3).executionScope,undefined);
 const chosen={...base,executionScope:'ON_SITE',executionNeedRevision:3};
 assert.equal(reconcile(chosen,['ON_SITE','REMOTE'],3).executionScope,'ON_SITE');
 assert.equal(reconcile(chosen,['ON_SITE','REMOTE'],4).executionScope,undefined);
 assert.equal(reconcile(chosen,[],3).executionScope,undefined);
 assert.equal(reconcile(chosen,undefined,3).executionScope,undefined);
});


test('mixed stale review uses explicit scope across owned read, command and snapshot',()=>{
 const sql=read('scripts/sql/need_mixed_execution_application_candidate.sql'),client=read('src/data/myApplicationsClientService.ts'),writer=read('src/data/ru4Production.ts'),route=read('src/app/(app)/moje-prijave.tsx'),ui=read('src/ui/v2/MyApplicationsPresentation.tsx');
 assert.ok(sql.includes('SOURCE_ONLY'));
 assert.ok(sql.includes('rpc_resolve_stale_response_with_scope_v2'));
 assert.ok(sql.includes('provider_capacity_category_id, execution_scope'));
 // Reconfirmation uses current-revision signed task scope, not a second needs column.
 assert.ok(sql.includes("assert_application_execution_scope_v1(v_need.id,v_actor,v_need.execution_location_mode,(v_need.execution_location_mode IN ('STATIONARY','AREA_BASED') AND private.taxonomy_need_scope_admitted_v2(v_need.id,'REMOTE')),p_execution_scope,v_match)"));
 assert.ok(sql.includes('WHERE private.taxonomy_need_scope_admitted_v2(p_need_id,s.scope)'));
 assert.ok(!sql.includes('v_need.accepts_remote'));
 assert.ok(client.includes('new Set(scopes).size!==scopes.length'));
 assert.ok(writer.includes('receipt.executionScope!==input.executionScope'));
 assert.ok(route.includes('matchingExecutionScopes?.includes(value)'));
 assert.equal(ui.split('|| scopeRequired').length,3);
});

test('owner reads immutable execution choice and blocks invalid mixed selections',()=>{
 const sql=read('scripts/sql/need_mixed_execution_application_candidate.sql'),client=read('src/data/candidateClientService.ts'),face=read('src/ui/v2/CandidateFace.tsx'),detail=read('src/ui/v2/ApplicationSelectionPresentation.tsx');
 assert.ok(sql.includes('public.rpc_list_need_candidates_page(uuid,integer,timestamp with time zone,uuid)'));
 assert.ok(sql.includes('public.rpc_list_need_candidates(uuid)'));
 assert.equal(sql.split("'executionScope', c.execution_scope").length,3);
 assert.equal(sql.split('and not c.execution_scope_review_required').length,3);
 assert.ok(sql.includes('MIXED_CANDIDATE_SCOPE_METADATA_DRIFT'));
 assert.ok(client.includes('CANDIDATE_EXECUTION_SCOPE_INVALID'));
 assert.ok(client.includes('raw.executionScopeReviewRequired !== true'));
 assert.ok(face.includes("k.nacinIzvrsenja==='REMOTE'?'Na daljinu'"));
 assert.ok(detail.includes('candidate.nacinIzvrsenjaZahtevaPotvrdu].join'));
 assert.ok(detail.includes('candidateExecutionLabel(candidate)'));
});

test('remote agreement projections do not inherit physical task location and change cannot erase scope',()=>{
 const sql=read('scripts/sql/need_mixed_execution_application_candidate.sql'),client=read('src/data/agreementClientService.ts');
 assert.ok(sql.includes('MIXED_AGREEMENT_READ_METADATA_DRIFT'));
 assert.equal(sql.split("->>'executionScope'='REMOTE' THEN NULL ELSE").length,9);
 assert.ok(client.includes("putanjaTekst: mode === 'REMOTE' ? ''"));
 assert.ok(client.includes("AGREEMENT_EXECUTION_SCOPE_INVALID"));
 assert.ok(client.includes("executionScope === 'ON_SITE' && mode !== 'PHYSICAL'"));
 assert.equal(client.split('proposal.terms.executionScope !== accepted.executionScope').length,3);
});


test('mixed reconfirmation requires receipt and immutable own version scope',()=>{
 const sql=read('scripts/sql/need_mixed_execution_application_candidate.sql'),client=read('src/data/myApplicationsClientService.ts'),route=read('src/app/(app)/moje-prijave.tsx'),writer=read('src/data/ru4Production.ts');
 assert.ok(sql.includes('r.id=p_response_id AND r.need_id=p_need_id AND r.worker_account_id=u'));
 assert.ok(sql.includes('s.response_id=r.id AND s.response_version=r.current_version'));
 assert.ok(sql.includes('PERFORM private.closure_assert_open(u)'));
 assert.ok(sql.includes('GRANT EXECUTE ON FUNCTION public.rpc_read_own_application_command_state_v1(uuid,uuid) TO authenticated;'));
 assert.ok(client.includes("row.execution_scope !== null && row.execution_scope !== 'ON_SITE' && row.execution_scope !== 'REMOTE'"));
 assert.ok(route.includes('row.executionScope === pending.intent.command.executionScope'));
 assert.ok(route.includes('receipt.executionScope === pending.intent.command.executionScope'));
 assert.ok(writer.includes('receipt.executionScope!==input.executionScope'));
});


test('owned application list and exact location preserve the accepted alternative',()=>{
 const sql=read('scripts/sql/need_mixed_execution_application_candidate.sql'),client=read('src/data/applicationClientService.ts'),face=read('src/ui/v2/ApplicationFace.tsx'),card=read('src/ui/v2/PrijavaCard.tsx');
 assert.ok(sql.includes('MIXED_OWN_APPLICATION_READ_METADATA_DRIFT'));
 assert.ok(sql.includes("'executionScope', m.execution_scope"));
 assert.ok(sql.includes("'executionScope', p.execution_scope"));
 assert.ok(sql.includes("NOT EXISTS(SELECT 1 FROM public.agreement_execution e WHERE e.agreement_id=a.id AND e.mode='REMOTE')"));
 assert.ok(sql.includes("first_version.terms->>'executionScope'='ON_SITE' AND current_version.terms->>'executionScope'='ON_SITE'"));
 assert.ok(client.includes('APPLICATION_EXECUTION_SCOPE_INVALID'));
 assert.ok(face.includes("row.nacinIzvrsenja==='REMOTE'?'Na daljinu':'Na lokaciji'"));
 assert.ok(card.includes('model.term, model.place, model.executionLabel'));
 assert.ok(face.includes("row.nacinIzvrsenja !== 'REMOTE' && row.podrucjeTekst?.trim()"));
});


test('named application review reads forward the exact owned abort signal on all four paths',async()=>{
 const ts=requireTypeScript(), source=read('src/data/myApplicationsClientService.ts');
 const compiled=ts.transpileModule(source,{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText;
 const mod={exports:{}}, signal=new AbortController().signal, calls=[];
 const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
 const builder=kind=>({select(){return this},eq(){return this},abortSignal(value){calls.push([kind,value]);return this},
   maybeSingle(){assert.deepEqual(calls.at(-1),[kind,signal]);return Promise.resolve({data:null})}});
 const client={from:()=>builder('owned-row'),rpc:name=>builder(name)};
 const dependencies=new Map();
 const imports=name=>{
   if(name==='./supabaseClient') return {supabaseKlijent:()=>client};
   if(name==='../store/sesija') return {sesijaSada:()=>({user:{id:id(1)},accountRevision:1})};
   if(dependencies.has(name)) return dependencies.get(name);
   const file={'../lib/calendarTime':'src/lib/calendarTime.ts','./serverReceipt':'src/data/serverReceipt.ts',
     './agreementCoreRetention':'src/data/agreementCoreRetention.ts'}[name];
   if(!file) throw Error('UNEXPECTED_APPLICATION_IMPORT:'+name);
   const dependency={exports:{}},code=ts.transpileModule(read(file),{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText;
   new Function('module','exports','require',code)(dependency,dependency.exports,imports);
   // Only the transport owner is inert; real receipt/retention validators and
   // expiry refusals stay active as new production imports are linked.
   const exports=name==='./serverReceipt'?{...dependency.exports,readOwnedResult:async options=>options.request(signal)}:dependency.exports;
   dependencies.set(name,exports);return exports;
 };
 new Function('module','exports','require',compiled)(mod,mod.exports,imports);
 const p={prijavaId:id(2),potrebaId:id(3),prijavaVerzija:2,potrebaRevizija:3,prijavaRevizija:1};
 await mod.exports.readApplicationCommandState(p);
 await mod.exports.readApplicationCommandState(p,true);
 await mod.exports.readExistingApplicationInterval(p);
 await mod.exports.readStaleApplicationCapacity(p);
 assert.deepEqual(calls,[['rpc_read_own_application_command_state_v1',signal],['rpc_read_own_application_command_state_v1',signal],
   ['owned-row',signal],['rpc_get_stale_response_capacity_v1',signal]]);
 const coreRetention=imports('./agreementCoreRetention').decodeAgreementCoreRetention({schemaVersion:1,state:'MINIMIZED',
   calendarYears:3,calendarZone:'UTC',completedAt:'2023-12-14T12:00:00Z',coveredSlots:1});
 assert.ok(coreRetention);
 for(const readExpired of [mod.exports.readExistingApplicationInterval,mod.exports.readStaleApplicationCapacity])
   assert.equal((await readExpired({...p,coreRetention})).kod,'AGREEMENT_CONTENT_EXPIRED');
 assert.equal(calls.length,4,'expired content cannot dispatch either edit read');
});
