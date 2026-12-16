'use strict';
// WI-39 client: a server hint re-reads the notification list quietly; one shared channel per account; no polling.
// Real TS through the harness with an inert transport. Hosted Realtime and Android are not proven here.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {createHarness,React,RTR,mount,unmount}=require('./ux-component-harness.cjs');
const A='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',B='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const load=()=>createHarness({'src/data/supabaseClient.ts':{supabaseKlijent:()=>({})},'src/store/sesija.ts':{sesijaSada:()=>({})}});

function signal(owner){
 const opened=[];
 const h=load();
 const make=h.load('src/data/inboxSignalService.ts').createInboxSignalService({owner:()=>owner,activity:()=>owner.activity??'active',
  open:topic=>{const ch={topic,broadcast:null,status:null,removed:0};opened.push(ch);
   return {broadcast:cb=>{ch.broadcast=cb;},subscribe:cb=>{ch.status=cb;},remove:()=>{ch.removed++;}};}});
 return {opened,make};
}
const scope=(owner,hits,extra={})=>({accountId:owner.accountId,accountRevision:owner.accountRevision,isCurrent:()=>true,onHint:()=>hits.push(1),...extra});

test('one private topic per account is shared by the bell and the list and closes with the last reader',()=>{
 const owner={accountId:A,accountRevision:1,sessionEpoch:2},{opened,make}=signal(owner),bell=[],list=[];
 const stopBell=make(scope(owner,bell)),stopList=make(scope(owner,list));
 assert.equal(opened.length,1);assert.equal(opened[0].topic,'inbox:'+A);
 opened[0].broadcast();assert.equal(bell.length,1);assert.equal(list.length,1);
 stopBell();assert.equal(opened[0].removed,0);opened[0].broadcast();assert.equal(bell.length,1);assert.equal(list.length,2);
 stopList();assert.equal(opened[0].removed,1);opened[0].broadcast();assert.equal(list.length,2,'a closed channel hints nobody');
});
test('the first join is the opening read; a rejoin catches up once',()=>{
 const owner={accountId:A,accountRevision:1,sessionEpoch:2},{opened,make}=signal(owner),hits=[];
 make(scope(owner,hits));opened[0].status('SUBSCRIBED');assert.equal(hits.length,0);
 opened[0].status('CHANNEL_ERROR');assert.equal(hits.length,0);opened[0].status('SUBSCRIBED');assert.equal(hits.length,1);
});
test('token refresh retains the account channel; a new account incarnation, background or blur does not receive old hints',()=>{
 const owner={accountId:A,accountRevision:1,sessionEpoch:2},{opened,make}=signal(owner),hits=[],blurred=[];
 make(scope(owner,hits));make(scope(owner,blurred,{isCurrent:()=>false}));
 owner.sessionEpoch=3;opened[0].broadcast();assert.equal(hits.length,1,'token rotation keeps the same account channel');
 const refreshed=[];const stopRefreshed=make(scope(owner,refreshed));
 assert.equal(opened.length,1,'token rotation opens no second channel');stopRefreshed();
 owner.activity='background';opened[0].broadcast();assert.equal(hits.length,1,'background');owner.activity='active';
 opened[0].broadcast();assert.equal(hits.length,2);assert.equal(blurred.length,0);
 owner.accountRevision=2;opened[0].broadcast();assert.equal(hits.length,2,'old account incarnation');
 owner.accountId=B;const other=[];make(scope(owner,other));
 assert.equal(opened[0].removed,1,'the old account channel closes');assert.equal(opened[1].topic,'inbox:'+B);
 opened[0].broadcast();assert.equal(hits.length,2);
 assert.equal(make(scope({accountId:'not-a-uuid',accountRevision:1},[]))(),undefined);assert.equal(opened.length,2);
});
test('focused Inbox keeps its read and subscription through token rotation, then retires on account change',async()=>{
 const session={user:{id:A},accountRevision:1,sessionEpoch:1};
 const calls={start:0,stop:0,subscribe:0,unsubscribe:0};
 const listeners=new Set();
 const h=createHarness({
  'expo-router':{useFocusEffect:fn=>React.useEffect(fn,[fn])},
  'react-native':{AppState:{currentState:'active',addEventListener:(_,fn)=>{listeners.add(fn);return{remove:()=>listeners.delete(fn)};}}},
  'src/store/sesija.ts':{useSesija:()=>session,sesijaSada:()=>session},
  'src/data/inboxModel.ts':{createInboxModel:()=>{
   const state={page:null,loading:false,paging:false,acting:null,error:null,unavailable:false};
   return {subscribe:()=>()=>{},snapshot:()=>state,canNavigate:()=>true,
    start(){calls.start++;},stop(){calls.stop++;},arrived:async()=>{}};
  }},
  'src/data/inboxClientService.ts':{inboxClientService:{}},
  'src/data/activityMessageTargetService.ts':{activityMessageTargetService:{}},
  'src/data/activityApplicationTargetService.ts':{activityApplicationTargetService:{}},
  'src/data/applicationChatClientService.ts':{applicationMessageTargetOf:async()=>null},
  'src/data/inboxSignalService.ts':{subscribeInboxSignal:()=>{calls.subscribe++;return()=>{calls.unsubscribe++;};}},
  'src/data/agreementIncomingRefresh.ts':{createAgreementIncomingRefresh:()=>({hint(){},stop(){}})},
 });
 const {useInbox}=h.load('src/hooks/useInbox.ts');
 function Host(){useInbox(null);return null;}
 const rendered=await mount(Host,{});
 assert.deepEqual(calls,{start:1,stop:0,subscribe:1,unsubscribe:0});
 await RTR.act(async()=>{for(const fn of listeners)fn('active');for(const fn of listeners)fn('active');});
 assert.deepEqual(calls,{start:1,stop:0,subscribe:1,unsubscribe:0},'duplicate active signals retain the owned read and listener');
 await RTR.act(async()=>{for(const fn of listeners)fn('background');});
 await RTR.act(async()=>{for(const fn of listeners)fn('active');});
 assert.deepEqual(calls,{start:2,stop:1,subscribe:2,unsubscribe:1},'a real foreground return refreshes once');
 session.sessionEpoch++;
 await RTR.act(async()=>rendered.update(React.createElement(Host)));
 assert.deepEqual(calls,{start:2,stop:1,subscribe:2,unsubscribe:1},'a refreshed token does not clear or reread the list');
 session.accountRevision++;
 await RTR.act(async()=>rendered.update(React.createElement(Host)));
 assert.deepEqual(calls,{start:3,stop:2,subscribe:3,unsubscribe:2},'new account incarnation replaces the old lease');
 await unmount(rendered);
});

const item=(id,at,read=null)=>({id,eventType:'RESPONSE_RECEIVED',role:'REQUESTER',occurredAt:at,readAt:read,title:'t',body:'b',family:'f'});
function model(pages){
 const h=load(),calls=[];
 const m=h.load('src/data/inboxModel.ts').createInboxModel({list:async(role,cursor)=>{calls.push(cursor??null);return pages.shift();},read:async()=>null,readAll:async()=>{},resolve:async()=>({kind:'UNAVAILABLE'})},null,()=>true);
 return {m,calls};
}
const flush=()=>new Promise(r=>setImmediate(r));
test('an arrival puts the new head on top quietly and keeps the older pages already loaded',async()=>{
 const p1={items:[item('e3','2026-12-06T10:03:00Z'),item('e2','2026-12-06T10:02:00Z')],hasMore:true,unreadCount:2,asOf:'x'};
 const p2={items:[item('e1','2026-12-06T10:01:00Z')],hasMore:false,unreadCount:2,asOf:'x'};
 const head={items:[item('e4','2026-12-06T10:04:00Z'),item('e3','2026-12-06T10:03:00Z')],hasMore:true,unreadCount:3,asOf:'y'};
 const {m}=model([p1,p2,head]);const seen=[];m.subscribe(()=>seen.push(m.snapshot().loading));
 m.start();await flush();await m.more();seen.length=0;
 await m.arrived();
 const s=m.snapshot();
 assert.deepEqual(s.page.items.map(x=>x.id),['e4','e3','e2','e1']);
 assert.equal(s.page.unreadCount,3);assert.equal(s.page.hasMore,false,'the loaded tail keeps its own end');
 assert.deepEqual(seen.filter(Boolean),[],'no spinner for a hint');
});
test('a failed hint read keeps the list and shows no error; a hint while acting or paging waits',async()=>{
 const p1={items:[item('e1','2026-12-06T10:01:00Z')],hasMore:false,unreadCount:1,asOf:'x'};
 const h=load();let fail=false,n=0;
 const m=h.load('src/data/inboxModel.ts').createInboxModel({list:async()=>{n++;if(fail)throw new Error('NET');return p1;},read:async()=>null,readAll:async()=>{},resolve:async()=>({kind:'UNAVAILABLE'})},null,()=>true);
 m.start();await flush();fail=true;await m.arrived();
 assert.equal(m.snapshot().error,null);assert.deepEqual(m.snapshot().page.items.map(x=>x.id),['e1']);assert.equal(n,2);
 m.stop();await m.arrived();assert.equal(n,2,'a stopped list reads nothing');
});
test('an arrival during older-page loading re-reads the head after pagination settles',async()=>{
 const p1={items:[item('e3','2026-12-06T10:03:00Z'),item('e2','2026-12-06T10:02:00Z')],hasMore:true,unreadCount:2,asOf:'x'};
 const p2={items:[item('e1','2026-12-06T10:01:00Z')],hasMore:false,unreadCount:2,asOf:'x'};
 const head={items:[item('e4','2026-12-06T10:04:00Z'),item('e3','2026-12-06T10:03:00Z')],hasMore:true,unreadCount:3,asOf:'y'};
 let releasePage;const pageWait=new Promise(resolve=>{releasePage=resolve;});let reads=0;
 const h=load();
 const m=h.load('src/data/inboxModel.ts').createInboxModel({list:async()=>{
  reads++;return reads===1?p1:reads===2?pageWait:head;
 },read:async()=>null,readAll:async()=>{},resolve:async()=>({kind:'UNAVAILABLE'})},null,()=>true);
 m.start();await flush();
 const paging=m.more();assert.equal(m.snapshot().paging,true);
 await m.arrived();
 releasePage(p2);await paging;await flush();
 assert.equal(reads,3,'the older-page read cannot cover a new head event');
 assert.deepEqual(m.snapshot().page.items.map(x=>x.id),['e4','e3','e2','e1']);
 assert.equal(m.snapshot().page.unreadCount,3);
});
test('an arrival during the opening read catches up once, unless the inbox blurred',async()=>{
 for(const blur of [false,true]){
  const old={items:[item('e1','2026-12-06T10:01:00Z')],hasMore:false,unreadCount:1,asOf:'x'};
  const fresh={items:[item('e2','2026-12-06T10:02:00Z'),...old.items],hasMore:false,unreadCount:2,asOf:'y'};
  let release;const waiting=new Promise(resolve=>{release=resolve;});let reads=0;
  const h=load();const m=h.load('src/data/inboxModel.ts').createInboxModel({list:async()=>{
   reads++;return reads===1?waiting:fresh;
  },read:async()=>null,readAll:async()=>{},resolve:async()=>({kind:'UNAVAILABLE'})},null,()=>true);
  m.start();await m.arrived();if(blur)m.stop();release(old);await flush();
  assert.equal(reads,blur?1:2);
  assert.deepEqual(m.snapshot().page?.items.map(x=>x.id)??[],blur?[]:['e2','e1']);
 }
});
test('hints during one quiet head read share it and request only one trailing read',async()=>{
 const first={items:[item('e1','2026-12-06T10:01:00Z')],hasMore:false,unreadCount:1,asOf:'x'};
 const second={items:[item('e2','2026-12-06T10:02:00Z'),...first.items],hasMore:false,unreadCount:2,asOf:'y'};
 const third={items:[item('e3','2026-12-06T10:03:00Z'),...second.items],hasMore:false,unreadCount:3,asOf:'z'};
 let release;const waiting=new Promise(resolve=>{release=resolve;});let reads=0;
 const h=load();
 const m=h.load('src/data/inboxModel.ts').createInboxModel({list:async()=>{
  reads++;return reads===1?first:reads===2?waiting:third;
 },read:async()=>null,readAll:async()=>{},resolve:async()=>({kind:'UNAVAILABLE'})},null,()=>true);
 m.start();await flush();
 const pending=m.arrived();
 await m.arrived();await m.arrived();
 assert.equal(reads,2,'repeated hints do not start overlapping head reads');
 release(second);await pending;await flush();
 assert.equal(reads,3,'the hints request one fresh read after the first settles');
 assert.deepEqual(m.snapshot().page.items.map(x=>x.id),['e3','e2','e1']);
});
test('a quiet head reply waits for an overlapping older-page read before replacing the list',async()=>{
 const first={items:[item('e2','2026-12-06T10:02:00Z')],hasMore:true,unreadCount:1,asOf:'x'};
 const older={items:[item('e1','2026-12-06T10:01:00Z')],hasMore:false,unreadCount:1,asOf:'x'};
 const head={items:[item('e3','2026-12-06T10:03:00Z'),...first.items],hasMore:true,unreadCount:2,asOf:'y'};
 let releaseHead,releaseOlder;const headWait=new Promise(resolve=>{releaseHead=resolve;});
 const olderWait=new Promise(resolve=>{releaseOlder=resolve;});let reads=0;
 const h=load();
 const m=h.load('src/data/inboxModel.ts').createInboxModel({list:async()=>{
  reads++;return reads===1?first:reads===2?headWait:reads===3?olderWait:head;
 },read:async()=>null,readAll:async()=>{},resolve:async()=>({kind:'UNAVAILABLE'})},null,()=>true);
 m.start();await flush();const quiet=m.arrived();const paging=m.more();
 releaseHead(head);await quiet;
 assert.equal(m.snapshot().paging,true);
 assert.deepEqual(m.snapshot().page.items.map(x=>x.id),['e2'],'quiet read cannot discard a page in progress');
 releaseOlder(older);await paging;await flush();
 assert.equal(reads,4,'one queued head read follows pagination');
 assert.deepEqual(m.snapshot().page.items.map(x=>x.id),['e3','e2','e1']);
});
test('blur retires a pending quiet read and its hints before the next visit',async()=>{
 const old={items:[item('e1','2026-12-06T10:01:00Z')],hasMore:false,unreadCount:1,asOf:'x'};
 const fresh={items:[item('e2','2026-12-06T10:02:00Z')],hasMore:false,unreadCount:1,asOf:'y'};
 let release;const waiting=new Promise(resolve=>{release=resolve;});let reads=0;
 const h=load();
 const m=h.load('src/data/inboxModel.ts').createInboxModel({list:async()=>{
  reads++;return reads===1?old:reads===2?waiting:fresh;
 },read:async()=>null,readAll:async()=>{},resolve:async()=>({kind:'UNAVAILABLE'})},null,()=>true);
 m.start();await flush();
 const pending=m.arrived();await m.arrived();
 m.stop();m.start();await flush();
 release(old);await pending;await flush();
 assert.equal(reads,3,'the next visit has its own opening read and no old trailing hint');
 assert.deepEqual(m.snapshot().page.items.map(x=>x.id),['e2']);
});
const deferred=()=>{let resolve,reject;const promise=new Promise((yes,no)=>{resolve=yes;reject=no;});return{promise,resolve,reject};};
for(const action of ['markRead','open'])for(const headFirst of [false,true]){
 test(`a started quiet hint survives ${action} when ${headFirst?'the old head':'the action'} settles first`,async()=>{
  const row=item('e1','2026-12-06T10:01:00Z');
  const readAt='2026-12-06T10:04:00Z';
  const initial={items:[row],hasMore:false,unreadCount:1,asOf:'2026-12-06T10:02:00Z'};
  const arriving=item('e2','2026-12-06T10:03:00Z');
  const beforeAck={...initial,items:[arriving,row],unreadCount:2,asOf:'2026-12-06T10:03:30Z'};
  const afterAck={...beforeAck,items:[arriving,{...row,readAt}],unreadCount:1,asOf:'2026-12-06T10:05:00Z'};
  const head=deferred(),ack=deferred();let lists=0,readCalls=0;
  const m=load().load('src/data/inboxModel.ts').createInboxModel({
   list:async()=>{lists++;return lists===1?initial:lists===2?head.promise:afterAck;},
   read:async()=>{readCalls++;return ack.promise;},readAll:async()=>0,resolve:async()=>({kind:'UNAVAILABLE'}),
  },null,()=>true);
  m.start();await flush();const quiet=m.arrived();const acting=m[action](row);
  if(headFirst){
   head.resolve(beforeAck);await quiet;
   assert.equal(lists,2,'a stale head cannot start another read while the command is pending');
   assert.deepEqual(m.snapshot().page.items,[row],'the pre-command head cannot overwrite the owned row');
   ack.resolve(readAt);await acting;
  }else{
   ack.resolve(readAt);await acting;
   assert.equal(lists,2,'the invalidated quiet request still owns its single-flight slot');
   assert.equal(m.snapshot().page.items[0].readAt,readAt,'only the command receipt marks the row read');
   head.resolve(beforeAck);await quiet;
  }
  await flush();
  assert.equal(lists,3,'the interrupted hint must schedule exactly one authoritative head after both settle');
  assert.equal(readCalls,1,'catch-up does not repeat the acknowledgement');
  assert.deepEqual(m.snapshot().page.items.map(x=>x.id),['e2','e1']);
  assert.equal(m.snapshot().page.items[1].readAt,readAt);
  assert.equal(m.snapshot().page.unreadCount,1);
  m.stop();
 });
}
for(const succeeds of [false,true]){
 test(`read-all ${succeeds?'uses its required refresh once':'retains a hint interrupted by its failed command'}`,async()=>{
  const row=item('e1','2026-12-06T10:01:00Z');
  const initial={items:[row],hasMore:false,unreadCount:1,asOf:'2026-12-06T10:02:00Z'};
  const arriving=item('e2','2026-12-06T10:03:00Z');
  const oldHead={...initial,items:[arriving,row],unreadCount:2,asOf:'2026-12-06T10:03:30Z'};
  const fresh={...oldHead,items:[arriving,{...row,readAt:succeeds?'2026-12-06T10:04:00Z':null}],
   unreadCount:succeeds?1:2,asOf:'2026-12-06T10:05:00Z'};
  const head=deferred(),ack=deferred();let lists=0,readAllCalls=0;
  const m=load().load('src/data/inboxModel.ts').createInboxModel({
   list:async()=>{lists++;return lists===1?initial:lists===2?head.promise:fresh;},
   read:async()=>null,readAll:async through=>{assert.equal(through,initial.asOf);readAllCalls++;return ack.promise;},
   resolve:async()=>({kind:'UNAVAILABLE'}),
  },null,()=>true);
  m.start();await flush();const quiet=m.arrived();const acting=m.readAll();
  if(succeeds)ack.resolve(1);else ack.reject(new Error('unconfirmed command'));
  await acting;
  assert.equal(lists,succeeds?3:2,'only successful read-all already owns a fresh post-command read');
  head.resolve(oldHead);await quiet;await flush();
  assert.equal(lists,3,'one catch-up, with no redundant read after successful read-all');
  assert.equal(readAllCalls,1);
  assert.deepEqual(m.snapshot().page.items.map(x=>x.id),['e2','e1']);
  assert.equal(m.snapshot().page.items[1].readAt,succeeds?'2026-12-06T10:04:00Z':null);
  assert.equal(m.snapshot().error,succeeds?null:'action','a quiet catch-up is not a successful command receipt');
  m.stop();
 });
}
for(const action of ['markRead','open']){
 test(`a trailing head preserves the visible ${action} failure without inventing a read receipt`,async()=>{
  const row=item('e1','2026-12-06T10:01:00Z');
  const initial={items:[row],hasMore:false,unreadCount:1,asOf:'2026-12-06T10:02:00Z'};
  const fresh={...initial,items:[item('e2','2026-12-06T10:03:00Z'),row],unreadCount:2};
  const ack=deferred(),head=deferred();let lists=0;
  const m=load().load('src/data/inboxModel.ts').createInboxModel({
   list:async()=>{lists++;return lists===1?initial:head.promise;},read:async()=>ack.promise,
   readAll:async()=>0,resolve:async()=>({kind:'UNAVAILABLE'}),
  },null,()=>true);
  m.start();await flush();const acting=m[action](row);await m.arrived();
  ack.reject(new Error('unconfirmed acknowledgement'));await acting;
  assert.equal(m.snapshot().error,'action');assert.equal(lists,2);
  head.resolve(fresh);await flush();
  assert.deepEqual(m.snapshot().page.items.map(x=>x.id),['e2','e1']);
  assert.equal(m.snapshot().page.items[1].readAt,null);
  assert.equal(m.snapshot().page.unreadCount,2);
  assert.equal(m.snapshot().error,'action','successful list reading cannot hide the unsuccessful user action');
  m.stop();
 });
}
test('an interrupted hint and repeated hints stay coalesced, and account teardown cancels them',async()=>{
 for(const retire of [false,true]){
  const row=item('e1','2026-12-06T10:01:00Z');
  const initial={items:[row],hasMore:false,unreadCount:1,asOf:'2026-12-06T10:02:00Z'};
  const readAt='2026-12-06T10:04:00Z';
  const fresh={...initial,items:[item('e2','2026-12-06T10:03:00Z'),{...row,readAt}],unreadCount:1};
  const head=deferred(),ack=deferred();let lists=0,current=true;
  const m=load().load('src/data/inboxModel.ts').createInboxModel({
   list:async()=>{lists++;return lists===1?initial:lists===2?head.promise:fresh;},read:async()=>ack.promise,
   readAll:async()=>0,resolve:async()=>({kind:'UNAVAILABLE'}),
  },null,()=>current);
  m.start();await flush();const quiet=m.arrived();const acting=m.markRead(row);
  await m.arrived();await m.arrived();
  if(retire){current=false;m.stop();}
  head.resolve(initial);await quiet;ack.resolve(readAt);await acting;await flush();
  assert.equal(lists,retire?2:3);
  assert.deepEqual(m.snapshot().page?.items.map(x=>x.id)??[],retire?[]:['e2','e1']);
  if(!retire)assert.equal(m.snapshot().page.items[1].readAt,readAt,'coalesced catch-up preserves the confirmed read');
  m.stop();
 }
});
test('ordinary or rejected actions do not invent a catch-up read',async()=>{
 const row=item('e1','2026-12-06T10:01:00Z');
 const initial={items:[row],hasMore:false,unreadCount:1,asOf:'2026-12-06T10:02:00Z'};
 for(const action of ['open','markRead']){
  let lists=0;
  const m=load().load('src/data/inboxModel.ts').createInboxModel({list:async()=>{lists++;return initial;},
   read:async()=> '2026-12-06T10:04:00Z',readAll:async()=>0,resolve:async()=>({kind:'UNAVAILABLE'})},null,()=>true);
  m.start();await flush();await m[action](row);await flush();
  assert.equal(lists,1,'no hint was interrupted');m.stop();
 }
 const head=deferred();let lists=0;
 const m=load().load('src/data/inboxModel.ts').createInboxModel({list:async()=>{lists++;return lists===1?initial:head.promise;},
  read:async()=>{throw new Error('stale row must not issue a command');},readAll:async()=>0,
  resolve:async()=>({kind:'UNAVAILABLE'})},null,()=>true);
 m.start();await flush();const quiet=m.arrived();
 assert.equal(await m.markRead({...row,id:'other'}),false);
 assert.equal(await m.open({...row,id:'other'}),null);
 head.resolve(initial);await quiet;await flush();
 assert.equal(lists,2,'a rejected action does not invalidate the running hint');m.stop();
});
test('the inbox hook listens only while focused and in front, and never polls',()=>{
 const hook=fs.readFileSync(path.join(__dirname,'../src/hooks/useInbox.ts'),'utf8');
 assert.match(hook,/subscribeInboxSignal\(\{ accountId, accountRevision, isCurrent: model\.canNavigate/);
 assert.doesNotMatch(hook,/sessionEpoch/, 'a token refresh must not stop and restart the list');
 assert.match(hook,/refresh: \(\) => model\.arrived\(\)/);
 assert.match(hook,/else \{ quiet\(\); model\.stop\(\); \}/);
 assert.doesNotMatch(hook,/setInterval|setTimeout/);
 const service=fs.readFileSync(path.join(__dirname,'../src/data/inboxSignalService.ts'),'utf8');
 assert.match(service,/client\.channel\(topic, \{ config: \{ private: true \} \}\)/);
 assert.match(service,/'broadcast', \{ event: 'changed' \}/);
});
