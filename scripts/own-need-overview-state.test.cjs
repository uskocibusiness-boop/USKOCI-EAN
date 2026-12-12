'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const {React,RTR,createHarness,deferred,mount,unmount}=require('./ux-component-harness.cjs');
const ID='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const NEXT_ACCOUNT='cccccccc-cccc-4ccc-8ccc-cccccccccccc';

test('owned overview shows only the current task gate and recovery owner',async()=>{
 let need={id:ID,revizija:1,stanje:'NACRT',naslov:'Pomoć',pokrivenost:{popunjeno:0,preostalo:1}};
 let account='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
 let source={potreba:async()=>need};
 const gateReads=[],profileReads=[],controllers=[];
 let ownedRead;
 const ru4={remainingSearchState:async()=>({closed:false})};
 const initial=()=>({phase:'LOADING',snapshot:null,command:null,result:null,error:null,retryAllowed:false});
 class RecoveryController{
  constructor(){this.view=initial();this.listeners=new Set();controllers.push(this);}
  snapshot(){return this.view;}
  subscribe(fn){this.listeners.add(fn);return()=>this.listeners.delete(fn);}
  load(){this.emit(initial());}
  check(){}
  dispose(){this.listeners.clear();}
  emit(view){this.view=view;this.listeners.forEach(fn=>fn());}
 }
 const close=()=>{};
 const h=createHarness({
  'expo-router':{useLocalSearchParams:()=>({id:ID}),useFocusEffect:fn=>React.useEffect(fn,[fn]),router:{}},
  'react-native':{AppState:{currentState:'active',addEventListener:()=>({remove(){}})},Share:{share:async()=>{}}},
  '@react-native-async-storage/async-storage':{default:{}},
  'src/store/sesija.ts':{useSesija:()=>({user:{id:account},accountRevision:1}),sesijaSada:()=>({user:{id:account},accountRevision:1})},
  'src/store/uloga.ts':{useIzvor:()=>source},
  'src/hooks/useOwnedEditor.ts':{useOwnedEditor:read=>{ownedRead=read;return {data:{need,remainingClosed:false},loading:false,error:null,busy:false,uncertain:false,refresh(){},save(){}};}},
  'src/contracts/projections.ts':{STANJA_POTREBE:['NACRT','OBJAVLJENA']},
  'src/data/index.ts':{aiNeedV2Izvor:{}},
  'src/data/ownProfileClientService.ts':{ownProfileClientService:{read:()=>{const d=deferred();profileReads.push(d);return d.promise;}}},
  'src/data/reviewsClientService.ts':{reviewsClientService:{reputation:async()=>({ok:false})}},
  'src/data/serverReceipt.ts':{failure:(kod,poruka)=>({ok:false,kod,poruka}),positiveInteger:Number.isInteger,sameId:(a,b)=>a===b,uuid:()=>true},
  'src/data/ru4Production.ts':{ru4Production:ru4,knownRemainingSearchRefusal:()=>false},
  'src/data/needSearchRecoveryClientService.ts':{needSearchRecoveryClientService:{},knownSearchRecoveryRefusal:()=>false},
  'src/data/remainingSearchCloseAttempt.ts':{retainRemainingSearchCloseAttempt:()=>null},
  'src/data/needPublicationReadiness.ts':{needPublicationReadiness:{read:()=>{const d=deferred();gateReads.push(d);return d.promise;}}},
  'src/ui/needs/NeedSearchRecoveryController.ts':{NeedSearchRecoveryController:RecoveryController,initialSearchRecoveryView:initial},
  'src/ui/needs/NeedSearchRecoverySection.tsx':{NeedSearchRecoverySection:hDummy('RecoverySection')},
  'src/ui/needs/needSearchRecoveryCopy.ts':{needSearchRecoveryCopy:()=>null},
  'src/ui/needs/NeedLifecycleActions.tsx':{NeedLifecycleActions:hDummy('LifecycleActions'),needLifecycleEntries:()=>({})},
  'src/ui/v2/NeedPresentation.tsx':{NeedPresentation:hDummy('NeedPresentation')},
  'src/ui/v2/detail/TaskDecision.tsx':{TaskDecisionPublisher:hDummy('TaskDecisionPublisher')},
  'src/ui/v2/detail/taskShare.ts':{taskShareMessage:()=>''},
  'src/ui/v2/ownTaskOverview.ts':{missingPeople:()=>'',noApplicationsHelp:()=>null},
  'src/ui/location/LocationMapPreview.tsx':{LocationMapPreview:hDummy('LocationMapPreview')},
  'src/ui/media/ContextPhotos.tsx':{NeedPhotos:hDummy('NeedPhotos'),ProfilePhoto:hDummy('ProfilePhoto')},
  'src/ui/profile/ProfileFigures.tsx':{ratingText:()=>''},
  'src/ui/profile/workTrustModel.ts':{publicTrustFacts:()=>null},
  'src/ui/system/Avatar.tsx':{Avatar:hDummy('Avatar')},
  'src/ui/qa/TaskQaInline.tsx':{TaskQaInline:hDummy('TaskQaInline')},
  'src/ui/qa/useTaskQaInline.ts':{useTaskQaInline:()=>({state:{phase:'idle'},retry(){}})},
  'src/ui/system/ConfirmSheet.tsx':{useConfirmSheet:()=>({close,ask(){},sheet:null})},
  'src/ui/system/plural.ts':{plural:()=>''},
  'src/lib/idempotencija.ts':{noviZahtevId:()=>''},
 });
 const C=h.load('src/app/(app)/potrebe/[id]/pregled.tsx').default;
 const r=await mount(C,{});
 const overview=()=>r.root.findByType('NeedPresentation');
 try{
  const task=deferred(),search=deferred(),calls=[];
  source.potreba=()=>{calls.push('task');return task.promise;};
  ru4.remainingSearchState=()=>{calls.push('search');return search.promise;};
  const load=ownedRead();
  assert.deepEqual(calls.sort(),['search','task'],'independent reads start before either answer');
  task.resolve(null);
  assert.equal((await load).kod,'NEED_UNAVAILABLE','missing task retains its own failure without waiting for search state');
  search.reject(new Error('late search read failed'));
  const task2=deferred(),search2=deferred();
  source.potreba=()=>task2.promise;
  ru4.remainingSearchState=()=>search2.promise;
  const load2=ownedRead();
  search2.resolve({closed:true});task2.resolve(need);
  assert.deepEqual(await load2,{ok:true,podatak:{need,remainingClosed:true}});
  assert.equal(gateReads.length,1);
  await RTR.act(async()=>gateReads[0].resolve({ok:true,podatak:{kind:'READY'}}));
  assert.deepEqual(overview().props.readiness,{kind:'READY'});
  await RTR.act(async()=>controllers[0].emit({phase:'READY',snapshot:{needId:ID,revision:1,canReopen:true},command:null,result:null,error:null,retryAllowed:false}));
  assert.equal(overview().props.search.state.revision,1);
  need={...need,revizija:2};
  await RTR.act(async()=>r.update(React.createElement(C)));
  assert.equal(overview().props.readiness,null,'old publish result cannot authorize a new revision');
  assert.equal(gateReads.length,2);
  source={potreba:async()=>need};
  await RTR.act(async()=>r.update(React.createElement(C)));
  assert.equal(overview().props.search.state,null,'old recovery snapshot cannot cross a new source identity');
  assert.equal(controllers.length,2);
  await RTR.act(async()=>gateReads[1].resolve({ok:true,podatak:{kind:'READY'}}));
  assert.equal(overview().props.readiness,null,'a late gate answer cannot cross the new owner');
  const lateTask=deferred(),lateSearch=deferred();
  source.potreba=()=>lateTask.promise;
  ru4.remainingSearchState=()=>lateSearch.promise;
  const lateLoad=ownedRead();
  account=NEXT_ACCOUNT;
  await RTR.act(async()=>r.update(React.createElement(C)));
  lateSearch.resolve({closed:true});lateTask.resolve(need);
  assert.equal((await lateLoad).kod,'REVIEW_CHANGED','late task and search reads cannot cross an account change');
  await RTR.act(async()=>profileReads[0].resolve({ime:'Stari nalog',profileId:null}));
  assert.equal(overview().props.publisher.props.name,'Vi (Domaćin zadatka)','old account identity stays retired');
  await RTR.act(async()=>profileReads.at(-1).resolve({ime:'Novi nalog',profileId:'requester-profile',kind:'REQUESTER'}));
  assert.equal(overview().props.publisher.props.name,'Novi nalog (Vi)');
 }finally{await unmount(r);}
});

function hDummy(name){return props=>React.createElement(name,props,props.children);}
