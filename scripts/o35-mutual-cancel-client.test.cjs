'use strict';
// O-35 client: the service carries the server's answers about ending a Dogovor by agreement and refuses one it cannot read; the
// section says each state in the owner's words; "Otkažite Dogovor" opens the place where both ways stand; the notices open it.
// Real TS through the harness with a recording RPC. Not Android.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {createHarness}=require('./ux-component-harness.cjs');
const root=path.join(__dirname,'..'),read=f=>fs.readFileSync(path.join(root,f),'utf8');
const A='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',G='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',P='cccccccc-cccc-4ccc-8ccc-cccccccccccc',K='dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const T0='2026-12-06T12:00:00.000Z',T48='2026-12-08T12:00:00.000Z';
const proposal=(o={})=>({schema:'MUTUAL_CANCEL_V1',proposalId:P,agreementId:G,agreementVersion:1,status:'PENDING',proposedByMe:true,
 createdAt:T0,expiresAt:T48,respondedAt:null,note:null,...o});
const state=(o={})=>({schema:'AGREEMENT_MUTUAL_CANCEL_V1',agreementId:G,latest:null,canPropose:true,reasonRequired:true,asOf:T0,authoritative:true,...o});
function load(reply){
 const calls=[];
 const h=createHarness({'src/data/supabaseClient.ts':{supabaseKlijent:()=>({rpc:(name,args)=>{calls.push({name,args});return Promise.resolve(reply(name,args));}})},
  'src/store/sesija.ts':{sesijaSada:()=>({user:{id:A},accountRevision:1})}});
 return {m:h.load('src/data/mutualCancelClientService.ts'),calls};
}

test('decoders: exact shape, one open proposal, the Dogovor asked for',()=>{
 const {m}=load(()=>({}));
 assert.ok(m.decodeMutualCancelState(state(),G));
 assert.equal(m.decodeMutualCancelState(state({reasonRequired:false}),G).reasonRequired,false,'authoritative privacy exception');
 const oldDevState=state();delete oldDevState.reasonRequired;
 assert.equal(m.decodeMutualCancelState(oldDevState,G),null,'a missing server reason policy cannot be guessed by the client');
 assert.equal(m.decodeMutualCancelState(state({reasonRequired:null}),G),null,'new wire requires a boolean reason policy');
 assert.equal(m.decodeMutualCancelState(state({latest:proposal()}),G),null,'an open proposal and canPropose cannot both be');
 assert.ok(m.decodeMutualCancelState(state({latest:proposal(),canPropose:false}),G));
 assert.equal(m.decodeMutualCancelState(state(),A),null,'another Dogovor');
 assert.equal(m.decodeMutualCancelState({...state(),extra:1},G),null);
 assert.equal(m.decodeMutualCancelProposal(proposal({status:'ACCEPTED'})),null,'an answer has its time');
 assert.ok(m.decodeMutualCancelProposal(proposal({status:'ACCEPTED',respondedAt:T48})));
 assert.ok(m.decodeMutualCancelProposal(proposal({status:'EXPIRED'})),'expired is read without a write');
 assert.equal(m.decodeMutualCancelProposal(proposal({note:'  '})),null);
 assert.equal(m.decodeMutualCancelProposal(proposal({status:'MAYBE'})),null);
});

test('service: one call each, the note is optional, answers from the wrong side are refused',async()=>{
 let next=()=>({data:proposal({agreementVersion:3}),error:null});
 const {m,calls}=load(()=>next());
 const sent=await m.mutualCancelService.propose({agreementId:G,termsVersion:3,note:'  ',clientRequestId:K});
 assert.equal(sent.ok,true);
 assert.deepEqual(calls[0],{name:'rpc_propose_mutual_cancel_v1',args:{p_agreement_id:G,p_expected_terms_version:3,p_note:null,p_client_request_id:K}});
 next=()=>({data:proposal(),error:null});
 const answer=await m.mutualCancelService.respond(proposal(),true);
 assert.equal(answer.ok,false,'the responder never receives their own proposal');
 next=()=>({data:proposal({proposedByMe:false,status:'ACCEPTED',respondedAt:T48}),error:null});
 assert.equal((await m.mutualCancelService.respond(proposal(),true)).podatak.status,'ACCEPTED');
 next=()=>({data:null,error:null});
 const none=await m.mutualCancelService.read(G);assert.equal(none.ok,true);assert.equal(none.podatak,null,'not the caller\'s Dogovor');
 next=()=>({data:null,error:{message:'MUTUAL_CANCEL_PENDING'}});
 const refused=await m.mutualCancelService.propose({agreementId:G,termsVersion:3,note:'',clientRequestId:K});
 assert.equal(refused.kod,'MUTUAL_CANCEL_PENDING');assert.ok(m.MUTUAL_CANCEL_REFUSALS.has(refused.kod));
 assert.equal((await m.mutualCancelService.propose({agreementId:G,termsVersion:3,note:'x'.repeat(501),clientRequestId:K})).kod,'NOTE_TOO_LONG');
});

test('a settled proposal only confirms the action that was actually requested',async()=>{
 for(const [accept,status] of [[true,'ACCEPTED'],[false,'DECLINED']]){
  const h=load(()=>({data:proposal({proposedByMe:false,status,respondedAt:T48}),error:null}));
  assert.equal((await h.m.mutualCancelService.respond(proposal(),accept)).ok,true);
 }
 const competing=[
  [true,'DECLINED'],[true,'EXPIRED'],[true,'SUPERSEDED'],[false,'ACCEPTED'],[false,'WITHDRAWN'],
 ];
 for(const [accept,status] of competing){
  const h=load(()=>({data:proposal({proposedByMe:false,status,respondedAt:T48}),error:null}));
  const result=await h.m.mutualCancelService.respond(proposal(),accept);
  assert.equal(result.ok,false,`${accept ? 'accept' : 'decline'} must not claim ${status}`);
  assert.equal(result.kod,'MUTUAL_CANCEL_OUTCOME_CHANGED');
 }
 for(const status of ['WITHDRAWN','ACCEPTED','DECLINED','EXPIRED','SUPERSEDED']){
  const h=load(()=>({data:proposal({status,respondedAt:T48}),error:null}));
  const result=await h.m.mutualCancelService.withdraw(proposal());
  assert.equal(result.ok,status==='WITHDRAWN',`withdraw and ${status}`);
  if(status!=='WITHDRAWN') assert.equal(result.kod,'MUTUAL_CANCEL_OUTCOME_CHANGED');
 }
});

test('unilateral client forwards an empty reason to the guarded writer without inventing a receipt',async()=>{
 const calls=[];
 const h=createHarness({
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>({rpc:(name,args)=>{calls.push({name,args});return Promise.resolve({data:null,error:null});}})},
  'src/store/sesija.ts':{sesijaSada:()=>({user:{id:A},accountRevision:1}),onAccountChange:()=>()=>{}},
  'src/data/ownAgreementGroupsPage.ts':{decodeOwnAgreementPage:()=>null,isOwnAgreementPageRequest:()=>false},
 });
 const svc=h.load('src/data/agreementClientService.ts').agreementChangeService;
 const result=await svc.cancel(G,'',1,{accountId:A,accountRevision:1});
 assert.equal(result.ok,true);
 assert.deepEqual(calls,[{name:'rpc_cancel_agreement',args:{p_agreement_id:G,p_reason:'',p_expected_terms_version:1}}]);
 assert.equal((await svc.cancel(G,'x'.repeat(4001),1,{accountId:A,accountRevision:1})).ok,false);
 assert.equal(calls.length,1);
});

test('words: every state is said, formally and without a gendered participle',()=>{
 const src=read('src/ui/agreements/MutualCancelSection.tsx');
 for(const w of ['Predložite sporazumni prekid','Prihvatite prekid','Odbijte','Povucite predlog','Da, prekinite Dogovor','To ne utiče na pouzdanost',
  'ima 48 sati da odgovori','Napomena (nije obavezno)','Otkažite jednostrano']) assert.ok(src.includes(w),w);
 assert.doesNotMatch(src,/\/la\b|prihvatio|odbio|\bti\b|\btvoj/);
 const h=createHarness({'src/data/supabaseClient.ts':{supabaseKlijent:()=>({})},'src/store/sesija.ts':{sesijaSada:()=>({})}});
 const {mutualStatusLine}=h.load('src/ui/agreements/MutualCancelSection.tsx');
 const at=s=>({proposalId:P,agreementId:G,status:s,proposedByMe:true,createdAt:T0,expiresAt:T48,respondedAt:T48,note:null});
 assert.match(mutualStatusLine({...at('PENDING'),respondedAt:null},'Ana'),/^Čeka se odgovor do .+ u \d{2}:\d{2}\.$/);
 assert.match(mutualStatusLine({...at('PENDING'),proposedByMe:false,respondedAt:null},'Ana'),/^Odgovorite do /);
 assert.equal(mutualStatusLine(at('ACCEPTED'),'Ana'),'Dogovor je sporazumno prekinut. To ne utiče na pouzdanost.');
 assert.equal(mutualStatusLine(at('DECLINED'),'Ana'),'Ana: sporazumni prekid nije prihvaćen. Dogovor ostaje na snazi.');
 assert.equal(mutualStatusLine(at('EXPIRED'),null),'Predlog za sporazumni prekid je istekao bez odgovora.');
 assert.equal(mutualStatusLine(at('SUPERSEDED'),null),null);
});

test('"Otkažite Dogovor" opens the hub with both ways; the hub draws no second cancel; the notices open the changes',()=>{
 const screen=read('src/ui/agreements/AgreementActionsScreen.tsx');
 assert.match(screen,/onCancelAlone=\{snapshot\.actions\.canCancel \? \(\) => openForm\('CANCEL'\) : undefined\}/);
 const hub=read('src/ui/agreements/AgreementActionsPresentation.tsx');
 assert.match(hub,/actions\.canCancel && !mutual \? <V2Action tone="neutral" label="Otkažite Dogovor"/);
 assert.match(read('src/app/obavestenja.tsx'),/item\.eventType === 'EXECUTION_STATE_CHANGED' && MUTUAL_CANCEL_NOTICE_TITLES\.has\(item\.title\)/);
 const h=createHarness({'src/data/supabaseClient.ts':{supabaseKlijent:()=>({})},'src/store/sesija.ts':{sesijaSada:()=>({})}});
 const {inboxDestination,inboxActionLabel}=h.load('src/ui/notifications/inboxCopy.ts');
 const item={eventType:'EXECUTION_STATE_CHANGED',role:'WORKER',title:'Predlog za sporazumni prekid'};
 assert.equal(inboxDestination(item),'Otvara predlog za sporazumni prekid');assert.equal(inboxActionLabel(item),'Pogledajte predlog');
 assert.equal(inboxDestination({...item,title:'Status Dogovora je promenjen'}),'Otvara Dogovor','other execution notices are unchanged');
 // The server's titles are the ones the client knows.
 const sql=read('scripts/sql/o35_mutual_cancel_20261206.sql');
 for(const t of ['Predlog za sporazumni prekid','Sporazumni prekid nije prihvaćen']) assert.ok(sql.includes(`'${t}'`),t);
});

test('mutual cancellation receipt binds the proposal version and note and refuses impossible chronology',async()=>{
 const {m,calls}=load(()=>({data:proposal({agreementVersion:3,note:'Dogovorena napomena'}),error:null}));
 const command={agreementId:G,termsVersion:3,note:'Dogovorena napomena',clientRequestId:K};
 assert.equal((await m.mutualCancelService.propose(command)).ok,true);
 for(const changed of [{termsVersion:4},{note:'Druga napomena'}]){
  const r=await m.mutualCancelService.propose({...command,...changed});
  assert.equal(r.ok,false);assert.equal(r.kod,'MUTUAL_CANCEL_INVALID');
 }
 for(const changed of [{agreementVersion:0},{agreementVersion:1.5},{expiresAt:'2026-12-08T12:00:01Z'},{status:'DECLINED',respondedAt:'2026-12-05T12:00:00Z'},{note:'🙂'.repeat(501)}])
  assert.equal(m.decodeMutualCancelProposal(proposal(changed)),null);
 assert.ok(m.decodeMutualCancelProposal(proposal({createdAt:'2026-12-06T12:00:00.123456Z',expiresAt:'2026-12-08T12:00:00.123456Z'})));
 assert.equal((await m.mutualCancelService.respond(proposal(),'true')).ok,false);
 assert.equal(calls.length,3);
 for(const own of [true,false]){
  const h=load(()=>({data:proposal({proposedByMe:own}),error:null}));
  const r=own?await h.m.mutualCancelService.withdraw(proposal()):await h.m.mutualCancelService.respond(proposal(),true);
  assert.equal(r.ok,false,'PENDING is not an acknowledgement of an answer or withdrawal');
 }
});
test('mutual cancellation keeps an unresolved proposal key attached to the original command',()=>{
 const src=read('src/ui/agreements/MutualCancelSection.tsx');
 assert.match(src,/previous\.termsVersion !== command\.termsVersion/);
 assert.match(src,/previous\.note !== command\.note/);
 assert.match(src,/previous\.accountRevision !== command\.accountRevision/);
 assert.match(src,/void read\(\); return;/);
 assert.match(src,/inFlight\.current = true/);
 assert.match(src,/inFlight\.current = false/);
});

test('mutual cancellation parent refresh follows accepted state readback and stale reads retire',()=>{
 const src=read('src/ui/agreements/MutualCancelSection.tsx');
 assert.match(src,/generation !== readGeneration\.current/);
 assert.match(src,/mounted\.current = false; readGeneration\.current\+\+/);
 assert.match(src,/notifyEnd && termsVersion !== null && latest\?\.status === 'ACCEPTED'/);
 assert.match(src,/await read\(true\)/);
 assert.doesNotMatch(src,/result\.status === 'ACCEPTED'\) onEnded\(/);
 assert.match(read('src/ui/agreements/AgreementActionsScreen.tsx'),/key=\{\x60\$\{accountId\}:\$\{accountRevision\}:\$\{agreementId\}/);
});

test('one-sided cancellation form asks for a reason only when the server can keep its message',async()=>{
 const {React,RTR,mount,nodes,unmount}=require('./ux-component-harness.cjs');
 const host=name=>p=>React.createElement(name,p,p.children,p.footer,p.right);
 const h=createHarness({
  'phosphor-react-native':{ArrowClockwise:host('ArrowClockwise'),CaretDown:host('CaretDown')},
  'react-native-safe-area-context':{SafeAreaView:'SafeAreaView'},
  'src/ui/system/FlowFooter.tsx':{FlowFooter:host('FlowFooter')},
  'src/ui/system/ScreenChrome.tsx':{ScreenChrome:host('ScreenChrome'),ChromeIconButton:host('ChromeIconButton')},
  'src/ui/system/StateView.tsx':{StateView:host('StateView')},
  'src/ui/system/SuccessMark.tsx':{SuccessMark:host('SuccessMark')},
  'src/ui/v2/QuietReadState.tsx':{QuietReadState:host('QuietReadState')},
  'src/ui/calendar/CalendarControls.tsx':{CivilField:host('CivilField')},
  'src/ui/appFont.ts':{withAppFont:value=>value},
  'src/ui/system/motion.ts':{useReducedMotion:()=>true},
 });
 h.native.KeyboardAvoidingView='KeyboardAvoidingView';
 h.native.Animated={View:'AnimatedView',Value:class{setValue(){}interpolate(){return 0;}}};
 const Presentation=h.load('src/ui/agreements/AgreementActionsPresentation.tsx').AgreementActionsPresentation;
 const form={token:{},kind:'CANCEL',reentry:false,key:K,price:'',scope:'',reason:'',zone:'Europe/Belgrade',
  startDate:'',startTime:'',endDate:'',endTime:'',priceChanged:false,scopeChanged:false,startChanged:false,endChanged:false};
 const props={phase:'READY',snapshot:null,accountId:A,error:null,message:null,canRetry:false,needsReentry:false,journalKind:null,
  form,review:null,proposed:null,cancelReasonRequired:true,onBack:()=>{},onRefresh:()=>{},onOpenForm:()=>{},onEdit:()=>{},
  onPrepareForm:()=>{},onCloseForm:()=>{},onPrepare:()=>{},onSend:()=>{},onCloseReview:()=>{},onRetry:()=>{},onAcknowledge:()=>{}};
 const r=await mount(Presentation,props);
 try{
  const button=()=>nodes(r,n=>n.props.label==='Pogledajte otkazivanje')[0];
  assert.equal(button().props.disabled,true);
  await RTR.act(async()=>r.update(React.createElement(Presentation,{...props,cancelReasonRequired:false})));
  assert.equal(button().props.disabled,false);
  assert.ok(r.root.findAll(n=>typeof n.props.children==='string'&&n.props.children.includes('Razlog nije potreban')).length>0);
  await RTR.act(async()=>r.update(React.createElement(Presentation,{...props,form:{...form,reason:'Sačuvani nacrt'},cancelReasonRequired:false})));
  assert.ok(r.root.findAll(n=>n.props.accessibilityLabel==='Razlog otkazivanja Dogovora').length>0,
   'an earlier draft remains visible even though the reason cannot be delivered');
  const edits=[],terms={priceRsd:3500,priceBasis:'HOURLY',currency:'RSD',coveredSlots:2,executionScope:'ON_SITE',scopeNote:'Prenesite kutije',startsAt:null,endsAt:null};
  const snapshot={agreementId:G,agreementVersion:1,title:'Prenos kutija',counterpartName:'Ana',terms,proposals:[],
   actions:{canProposeChange:true,canCancel:true,canRespondChange:false,canWithdrawChange:false}};
  await RTR.act(async()=>r.update(React.createElement(Presentation,{...props,snapshot,onEdit:patch=>edits.push(patch)})));
  const radios=nodes(r,n=>n.type==='Press'&&n.props.accessibilityRole==='radio');
  assert.deepEqual(radios.map(n=>n.props.accessibilityLabel),['Promenio se termin','Zadatak više nije potreban','Rešeno je drugačije','Ne mogu da ispoštujem dogovor','Druga strana se ne javlja','Drugo']);
  assert.ok(nodes(r,n=>n.type==='T'&&n.children.includes('Prenos kutija')).length);
  assert.ok(nodes(r,n=>n.type==='T'&&n.children.includes('Ana')).length);
  await RTR.act(async()=>radios[5].props.onPress());
  const reasonInput=nodes(r,n=>n.type==='TextInput'&&n.props.accessibilityLabel==='Razlog otkazivanja Dogovora')[0];
  assert.ok(reasonInput);await RTR.act(async()=>reasonInput.props.onChangeText('Moj stvarni razlog.'));
  assert.deepEqual(edits,[{reason:'Moj stvarni razlog.'}]);
  await RTR.act(async()=>r.update(React.createElement(Presentation,{...props,snapshot,form:{...form,reentry:true,reason:'Tačan raniji tekst.'}})));
  assert.equal(nodes(r,n=>n.props.accessibilityRole==='radio').length,0,'replay keeps its exact-text input');
  assert.equal(nodes(r,n=>n.type==='TextInput'&&n.props.accessibilityLabel==='Razlog otkazivanja Dogovora')[0].props.value,'Tačan raniji tekst.');
  const pending={...snapshot,proposals:[{proposalId:P,proposedBy:K,termsAvailable:true,terms:{...terms,priceRsd:5000},reason:null}]};
  await RTR.act(async()=>r.update(React.createElement(Presentation,{...props,snapshot:pending,form:null})));
  assert.equal(nodes(r,n=>n.type==='T'&&n.children.includes('3.500 RSD/sat po osobi')).length,0,'current record starts folded while the proposal comparison remains visible');
  const currentTerms=nodes(r,n=>n.type==='Press'&&n.props.accessibilityLabel==='Važeći uslovi')[0];assert.ok(currentTerms);
  await RTR.act(async()=>currentTerms.props.onPress());
  assert.equal(nodes(r,n=>n.type==='T'&&n.children.includes('3.500 RSD/sat po osobi')).length,1);
  const propose=()=>nodes(r,n=>n.props.label==='Predložite izmenu');
  assert.equal(propose().length,0,'a second proposal cannot compete with the pending decision');
  const opened=[];
  const show=next=>RTR.act(async()=>r.update(React.createElement(Presentation,{...props,snapshot:next,form:null,onOpenForm:kind=>opened.push(kind)})));
  await show({...snapshot,actions:{...snapshot.actions,canProposeChange:false}});
  assert.equal(propose().length,0,'no proposal without current permission');
  await show({...snapshot,terms:null});
  assert.equal(propose().length,0,'unreadable current terms cannot be edited');
  await show(snapshot);
  assert.equal(propose().length,1);
  assert.ok(nodes(r,n=>n.props.accessibilityLabel==='Broj osoba: 2').length);
  assert.ok(nodes(r,n=>n.props.accessibilityLabel==='Način rada: Na licu mesta').length);
  await RTR.act(async()=>propose()[0].props.onPress());
  assert.deepEqual(opened,['PROPOSE'],'opening the proposal only opens its editor');
 }finally{await unmount(r);}
});

test('confirmation is never transferred to a refreshed proposal and accepted initial read refreshes the parent',async()=>{
 const {React,RTR,mount,nodes,target,press,unmount}=require('./ux-component-harness.cjs');
 let next=proposal({proposedByMe:false}),ended=0;const calls=[];
 const h=createHarness({'src/data/supabaseClient.ts':{supabaseKlijent:()=>({rpc:async(name,args)=>{
  calls.push({name,args});return {data:state({latest:next,canPropose:false}),error:null};
 }})},'src/store/sesija.ts':{sesijaSada:()=>({user:{id:A},accountRevision:1})}});
 const C=h.load('src/ui/agreements/MutualCancelSection.tsx').MutualCancelSection;
 const props={agreementId:G,account:{accountId:A,accountRevision:1},termsVersion:1,counterpartName:'Ana',current:()=>true,onEnded:()=>{ended++;}};
 const r=await mount(C,props);
 try{
  await press(target(r,'Prihvatite prekid'));assert.ok(target(r,'Da, prekinite Dogovor'));
  next=proposal({proposalId:K,proposedByMe:false});
  await RTR.act(async()=>r.update(React.createElement(C,{...props,current:()=>true})));
  assert.equal(nodes(r,n=>n.props.label==='Da, prekinite Dogovor').length,0);assert.ok(target(r,'Prihvatite prekid'));
  next=proposal({proposalId:K,proposedByMe:false,status:'ACCEPTED',respondedAt:T48});
  await RTR.act(async()=>r.update(React.createElement(C,{...props,current:()=>true})));
  assert.equal(ended,1);assert.ok(calls.every(c=>c.name==='rpc_agreement_mutual_cancel_v1'));
 }finally{await unmount(r);}
 const r2=await mount(C,props);try{assert.equal(ended,2);}finally{await unmount(r2);}
});

test('only the current mounted read may replace the proposal or announce an accepted ending',async()=>{
 const {React,RTR,mount,nodes,target,unmount,deferred}=require('./ux-component-harness.cjs');
 const first=deferred(),second=deferred();let reads=0,ended=0;
 const h=createHarness({'src/data/mutualCancelClientService.ts':{
  mutualCancelService:{read:()=>++reads===1?first.promise:second.promise},MUTUAL_CANCEL_REFUSALS:new Set()}});
 const C=h.load('src/ui/agreements/MutualCancelSection.tsx').MutualCancelSection;
 const props={agreementId:G,account:{accountId:A,accountRevision:1},termsVersion:1,counterpartName:'Ana',current:()=>true,onEnded:()=>{ended++;}};
 const r=await mount(C,props);
 try{
  await RTR.act(async()=>r.update(React.createElement(C,{...props,current:()=>true})));
  assert.equal(reads,2);
  await RTR.act(async()=>first.resolve({ok:true,podatak:state({latest:proposal({status:'ACCEPTED',respondedAt:T48}),canPropose:false})}));
  assert.equal(ended,0);
  assert.equal(nodes(r,n=>n.props.label==='Prihvatite prekid').length,0,'stale response cannot populate the view');
  await RTR.act(async()=>second.resolve({ok:true,podatak:state({latest:proposal({proposedByMe:false}),canPropose:false})}));
  assert.ok(target(r,'Prihvatite prekid'));
  assert.equal(ended,0);
 }finally{await unmount(r);}
});
