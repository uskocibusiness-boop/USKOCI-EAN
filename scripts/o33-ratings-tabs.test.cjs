'use strict';
// O-33 (owner, 06.12.2026): ratings in two tabs, "O meni" and "Koje sam dao/la", each review with the role it was given in.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {createHarness}=require('./ux-component-harness.cjs');
const read=f=>fs.readFileSync(path.join(__dirname,'..',f),'utf8');
const A='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',B='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const agreement=(myRole)=>({id:'cccccccc-cccc-4ccc-8ccc-cccccccccccc',stanje:'COMPLETED',naslov:'Krečenje sobe',ucesnici:[
 {id:A,profilId:null,ime:'Ja',inicijali:'J',uloga:myRole,viSte:true},
 {id:B,profilId:null,ime:'Druga strana',inicijali:'D',uloga:myRole==='uskocer'?'narucilac':'uskocer',viSte:false}]});
const context={targetAccountId:B,review:{rating:5,createdAt:'2026-12-01T10:00:00Z',comment:null}};

test('the tabs carry the owner\'s words',()=>{
 const s=read('src/ui/reviews/RatingsPresentation.tsx');
 assert.match(s,/\{ key: 'received', label: 'O meni' \}, \{ key: 'given', label: 'Koje sam dao\/la' \}/);
});

test('a given rating knows the role it was given in',()=>{
 const {givenRating}=createHarness({}).load('src/ui/reviews/givenRatings.ts');
 assert.equal(givenRating(agreement('uskocer'),context).givenAs,'WORKER');
 assert.equal(givenRating(agreement('narucilac'),context).givenAs,'REQUESTER');
 const unknown=agreement('narucilac');unknown.ucesnici[0].viSte=false;
 assert.equal(givenRating(unknown,context).givenAs,null);
 assert.equal(givenRating(agreement('uskocer'),context).person.name,'Druga strana');
});

test('received and given rows say the role in the same words',()=>{
 assert.match(read('src/ui/reviews/RatingsPresentation.tsx'),/row\.givenAs === 'WORKER' \? 'kad uskačete' : row\.givenAs === 'REQUESTER' \? 'kad tražite pomoć' : null/);
 assert.match(read('src/ui/reviews/ReceivedReviewsList.tsx'),/item\.receivedAs === 'WORKER' \? 'kad uskačete' : 'kad tražite pomoć'/);
});

test('a received long comment leaves its expand button outside the accessible rating summary',async()=>{
 const {React,mount,unmount}=require('./ux-component-harness.cjs');
 const h=createHarness({'src/ui/system/StateView.tsx':{StateView:()=>React.createElement('StateView')},
  'src/ui/reviews/RatingsPresentation.tsx':{StarsRow:()=>React.createElement('StarsRow'),},
  'src/ui/reviews/AgreementReviewPresentation.tsx':{tagLabels:{AS_AGREED:'Po dogovoru'}}});
 const {ReceivedReviewsList}=h.load('src/ui/reviews/ReceivedReviewsList.tsx');
 const review={reviewId:'dddddddd-dddd-4ddd-8ddd-dddddddddddd',rating:5,tags:['AS_AGREED'],createdAt:'2026-12-01T10:00:00Z',
  agreementId:'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',taskTitle:'Krečenje sobe',receivedAs:'WORKER',
  reviewer:{profileId:B,role:'REQUESTER',displayName:'Druga strana',avatarPath:null,masked:false},comment:'D'.repeat(220)};
 const r=await mount(ReceivedReviewsList,{view:{kind:'ready',mode:'ALL',items:[review],totalCount:1,notListedCount:0,
  hasMore:false,more:'idle',onMore:()=>{}}});
 try{
  const summaries=r.root.findAllByType('View').filter(node=>/^Ocena 5 od 5/.test(node.props.accessibilityLabel??''));
  assert.equal(summaries.length,1);
  const summary=summaries[0];
  const expand=r.root.findByProps({accessibilityLabel:'Prikažite ceo komentar'});
  assert.equal(summary.props.accessible,true);
  assert.match(summary.props.accessibilityLabel,/Po dogovoru/);
  for(let parent=expand.parent;parent;parent=parent.parent)assert.notEqual(parent,summary,'Expand is not nested in the accessible summary');
  assert.ok(expand.props.onPress);
 }finally{await unmount(r);}
});

// Actual mounted hook; pending reads must not unlock their replacement.
test('given ratings retire an old page on blur and preserve the replacement read lock and owner',async()=>{
 const {React,RTR,deferred,mount,unmount}=require('./ux-component-harness.cjs');
 const agreements=Array.from({length:16},(_,i)=>({...agreement('uskocer'),id:`agreement-${i}`}));
 let focused=true,session={user:{id:A},accountRevision:1},view,phase='initial';
 const old=deferred(),fresh=deferred(),calls=[];
 const empty={ok:true,podatak:{targetAccountId:B,review:null}};
 const readContext=(id,owner)=>{calls.push({id,owner,phase});return phase==='old'?old.promise:phase==='refresh'?fresh.promise:Promise.resolve(empty);};
 const readAgreements=async()=>agreements;
 const h=createHarness({'expo-router':{useIsFocused:()=>focused},'src/store/sesija.ts':{useSesija:()=>session,sesijaSada:()=>session},
  'src/data/agreementClientService.ts':{agreementClientService:{}},'src/data/reviewCommentsClientService.ts':{reviewCommentsClientService:{}},
  'src/hooks/useFocusedResource.ts':{useFocusedResource:()=>({data:agreements,loading:false,error:false,refresh:async()=>{}})}});
 const {useGivenRatings}=h.load('src/ui/reviews/useGivenRatings.ts');
 function Probe(){view=useGivenRatings(readAgreements,readContext);return null;}
 const r=await mount(Probe,{});
 try{
  assert.equal(view.older,true);assert.equal(calls.length,15);assert.equal(view.working,null);
  phase='old';await RTR.act(async()=>view.more());assert.equal(calls.length,16);
  focused=false;await RTR.act(async()=>r.update(React.createElement(Probe)));
  focused=true;phase='refresh';await RTR.act(async()=>r.update(React.createElement(Probe)));
  assert.equal(view.working,'refresh');assert.equal(calls.length,20);
  await RTR.act(async()=>old.resolve(empty));
  await RTR.act(async()=>{view.more();view.retryFailed();});assert.equal(calls.length,20);
  await RTR.act(async()=>fresh.resolve(empty));assert.equal(calls.length,31);assert.equal(view.working,null);
  phase='next';await RTR.act(async()=>view.more());assert.equal(calls.length,32);assert.equal(view.older,false);
  assert.ok(calls.every(call=>call.owner.accountId===A&&call.owner.accountRevision===1));
 }finally{await unmount(r);}
});

test('given ratings timeout aborts its underlying agreement read',async()=>{
 const {mount,unmount,React}=require('./ux-component-harness.cjs');
 let load,tick,requestSignal;
 const session={user:{id:A},accountRevision:1};
 const h=createHarness({'expo-router':{useIsFocused:()=>true},
  'src/store/sesija.ts':{useSesija:()=>session,sesijaSada:()=>session},
  'src/data/agreementClientService.ts':{agreementClientService:{}},
  'src/data/reviewCommentsClientService.ts':{reviewCommentsClientService:{}},
  'src/hooks/useFocusedResource.ts':{useFocusedResource:reader=>{load=reader;return{data:null,loading:true,error:false,refresh:async()=>{}}}},
 },{'src/ui/reviews/useGivenRatings.ts':{setTimeout:fn=>{tick=fn;return 1;},clearTimeout:()=>{}}});
 const {useGivenRatings}=h.load('src/ui/reviews/useGivenRatings.ts');
 const r=await mount(()=>{useGivenRatings(signal=>{requestSignal=signal;return new Promise(()=>{});});return null;},{});
 try{
  const waiting=load(new AbortController().signal);
  assert.equal(requestSignal.aborted,false);
  tick();
  await assert.rejects(waiting,/AGREEMENTS_READ_TIMEOUT/);
  assert.equal(requestSignal.aborted,true);
 }finally{await unmount(r);}
});
