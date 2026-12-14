'use strict';
// Actual reader selector, request owner, adapter and presentation states.
// Synthetic transport only; hosted SQL matcher has its separate R05 CI suite.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {ROOT,React,RTR,createHarness,deferred,mount,nodes,target,press,unmount}=require('./ux-component-harness.cjs');
const h=createHarness({'src/data/supabaseClient.ts':{supabaseKlijent:()=>{throw Error('No live API in offline UX test')}},'src/store/sesija.ts':{sesijaSada:()=>({user:null,accountRevision:0})},'expo-constants':{default:{expoConfig:{android:{package:'rs.uskoci.preview.qa'}}}}});
const {initialMarketplaceView}=h.load('src/data/marketplaceView.ts');
const {discoveryV1ViewPlan:plan,discoveryV1Opportunity:opportunity}=h.load('src/data/discoveryV1MarketplaceAdapter.ts');
const {createDiscoveryV1Owner:owner}=h.load('src/data/discoveryV1Owner.ts');
const eas=JSON.parse(fs.readFileSync(path.join(ROOT,'eas.json')));
const instant='2026-11-07T12:00:00Z',id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const filter=(extra={})=>({text:'',price:'all',where:'any',places:1,when:'any',dates:null,place:null,...extra});
const anchor=(key)=>({version:'DISCOVERY_V1',filterKey:key,timeAt:instant,publishedThrough:instant,expiresAt:'2026-11-07T12:30:00Z'});
function response(req){const key=req.filter.forMe?'1'.repeat(32):'2'.repeat(32),a=req.anchor??anchor(key);
 if(req.mode==='PAGE')return {version:'DISCOVERY_V1',mode:'PAGE',asOf:instant,filterKey:key,anchor:a,items:[],hasMore:false,nextCursor:null,
 counts:{kind:'exact_live',observedAt:instant,mapped:0,listed:0,inArea:0,withoutPoint:0,undated:0},availability:{hasKnownWorkMode:true,hasKnownSchedule:true,priceModes:[]}};
 if(req.mode==='MAP')return{version:'DISCOVERY_V1',mode:'MAP',asOf:instant,filterKey:key,anchor:a,coverageBounds:req.bounds,effectiveGrid:req.grid,wholeBounds:null,buckets:[],counts:{kind:'exact_live',observedAt:instant,mapped:0,withoutPoint:0}};
 throw Error('Unexpected transport operation '+req.mode);
}
function wire(){const calls=[];const o=owner(async req=>{calls.push(req);return response(req)});return {o,calls};}
test('UX02 preview and production carry one P6 Zadaci reader without a build gate',()=>{
 const route=fs.readFileSync(path.join(ROOT,'src/app/(app)/zadaci.tsx'),'utf8');
 assert.match(route,/<DiscoveryV1Route/);
 assert.doesNotMatch(route,/selectDiscoveryReader|<Discovery\b/);
 assert.doesNotMatch(JSON.stringify(eas),/EXPO_PUBLIC_P6_DISCOVERY_READER/);
});
test('UX02 ForMe changes the single list/map filter, not location or price units',()=>{const v={...initialMarketplaceView(),forMe:true,where:'onsite',price:'MY_PRICE',minBudgetRsd:1200,places:2};const p=plan(v);assert.equal(p.filter.forMe,true);assert.equal(p.filter.minBudgetRsd,1200);assert.equal(p.filter.places,2);assert.equal(p.filter.price,'MY_PRICE');assert.equal(p.filter.where,'onsite');});
test('UX02 disabling ForMe omits its optional wire key instead of fabricating membership',()=>assert.equal(Object.hasOwn(plan({...initialMarketplaceView(),forMe:false}).filter,'forMe'),false));
test('UX02 remote search removes physical scope and map area without inventing a pin',()=>{const p=plan({...initialMarketplaceView(),forMe:true,where:'remote',area:[18,44,21,46],pinPlace:'45.25:19.84',place:'Novi Sad'});assert.deepEqual(p.pageScope,{kind:'ALL'});assert.equal(p.filter.place,null);assert.equal(p.mapBounds,null);assert.equal(p.placesFacetArea,null);});
test('UX02 price basis and people survive the public card adapter',()=>{const r=opportunity({id:id(1),revision:1,title:'TEST nošenje',category:'Pomoć',status:'PUBLISHED',urgent:false,scheduleKind:'FLEXIBLE',startsAt:null,endsAt:null,executionLocationMode:'STATIONARY',taskCountryCode:'RS',taskTimezone:'Europe/Belgrade',verifiedIdentityRequired:false,approximateCity:'Novi Sad',approximateArea:'Liman',pin:{lat:45.25,lng:19.84,precision:'COARSE_1KM'},requiredSlots:5,coveredSlots:2,requiredSkills:[],requiredTools:[],requiredVehicles:[],requiredLicenses:[],minimumExperienceYears:null,priceMode:'MY_PRICE',requesterPriceRsd:1200,priceBasis:'HOURLY',requesterProfileId:id(2),responseDeadline:null,acceptsApplications:true,publicTopology:null,criticalConditions:[]});assert.equal(r.ponudjenaCena.iznos,1200);assert.equal(r.osnovaCene,'HOURLY');assert.equal(r.pokrivenost.preostalo,3);assert.deepEqual(r.priblizno,{lat:45.25,lng:19.84});});
test('UX02 PAGE and MAP share the same accepted ForMe anchor and filter',async()=>{const {o,calls}=wire();o.begin(filter({forMe:true}));assert.equal((await o.firstPage()).kind,'applied');assert.equal((await o.loadMap([18,44,21,46])).kind,'applied');assert.equal(calls.length,2);assert.deepEqual(calls[0].filter,calls[1].filter);assert.deepEqual(calls[1].anchor,o.snapshot().page.anchor);o.retire();});
test('UX02 toggling membership starts a new traversal and cannot reuse its old cursor',async()=>{const {o,calls}=wire();o.begin(filter({forMe:true}));await o.firstPage();o.begin(filter());await o.firstPage();assert.equal(calls[1].anchor,null);assert.equal(calls[1].after,null);assert.notEqual(o.snapshot().page.filterKey,calls[0].filter.forMe?'1'.repeat(32):'2'.repeat(32));o.retire();});
test('UX02 late ForMe response cannot replace the newly selected all-task traversal',async()=>{const d=deferred(),calls=[];const o=owner(req=>{calls.push(req);return req.filter.forMe?d.promise:Promise.resolve(response(req))});o.begin(filter({forMe:true}));const old=o.firstPage();o.begin(filter());await o.firstPage();d.resolve(response(calls[0]));assert.equal((await old).kind,'stale');assert.equal(o.snapshot().page.filterKey,'2'.repeat(32));o.retire();});
test('UX02 a session revoked during read cannot commit page state',async()=>{const d=deferred();let active=true,req;const o=owner(r=>{req=r;return d.promise},()=>active);o.begin(filter({forMe:true}));const pending=o.firstPage();active=false;d.resolve(response(req));assert.equal((await pending).kind,'stale');assert.equal(o.snapshot().page,null);o.retire();});
test('UX02 missing-profile refusal remains an error, never a fake empty success',async()=>{const o=owner(async()=>{throw Error('DISCOVERY_V1_FOR_ME_PROFILE_REQUIRED')});o.begin(filter({forMe:true}));await assert.rejects(o.firstPage(),/PROFILE_REQUIRED/);assert.equal(o.snapshot().page,null);o.retire();});
test('UX02 visible capsule offers both explicit scopes with the formal description',async()=>{const C=h.load('src/ui/v2/discovery/DiscoveryChipRow.tsx').DiscoveryChipRow;const calls=[];let r=await mount(C,{scope:'all',onScope:s=>calls.push(s),chips:[]});await press(target(r,'Za mene'));assert.deepEqual(calls,['forMe']);await RTR.act(async()=>r.update(React.createElement(C,{scope:'forMe',onScope:s=>calls.push(s),chips:[]})));await press(target(r,'Za mene'));assert.deepEqual(calls,['forMe','all']);assert.match(target(r,'Za mene').props.accessibilityHint,/Vašem/);await unmount(r);});
test('UX02 matching capsule is present in the active Discovery contract',async()=>{const C=h.load('src/ui/v2/discovery/DiscoveryChipRow.tsx').DiscoveryChipRow,r=await mount(C,{scope:'all',onScope:()=>{},chips:[]});assert.equal(nodes(r,n=>n.props.testID==='chip-for-me').length,1);await unmount(r);});
test('a generic chip rail without a profile-scope action does not show a dead capsule',async()=>{const C=h.load('src/ui/v2/discovery/DiscoveryChipRow.tsx').DiscoveryChipRow,r=await mount(C,{chips:[]});assert.equal(nodes(r,n=>n.props.testID==='chip-for-me').length,0);await unmount(r);});
test('V17 map and globe controls expose independent checked state with original artwork and callable actions',async()=>{
 for(const stacked of [false,true]){
  const h=createHarness({'src/ui/system/textScale.ts':{useLayoutClass:()=>({stacked})}}),calls=[];
  const C=h.load('src/ui/v2/discovery/DiscoveryChipRow.tsx').DiscoveryModeRow;
  const chips=[{key:'where:onsite',label:'Na lokaciji',selected:true,onPress:()=>calls.push('onsite')},
   {key:'where:remote',label:'Na daljinu',selected:true,onPress:()=>calls.push('remote')}];
  const r=await mount(C,{chips});
  try{
   assert.deepEqual(nodes(r,n=>n.type==='FactArt').map(n=>[n.props.kind,n.props.size,n.props.cut]),[['map',32,'art'],['remote',28,'art']]);
   for(const label of ['Na lokaciji','Na daljinu']){assert.equal(target(r,label).props.accessibilityState.selected,true);await press(target(r,label));}
   assert.deepEqual(calls,['onsite','remote']);
   assert.ok(nodes(r,n=>n.type==='T').every(n=>n.props.numberOfLines==null),'labels may wrap at large text sizes');
   await RTR.act(async()=>r.update(React.createElement(C,{chips:[chips[0],{...chips[1],selected:false}]})));
   assert.equal(target(r,'Na lokaciji').props.accessibilityState.selected,true);assert.equal(target(r,'Na daljinu').props.accessibilityState.selected,false);
  }finally{await unmount(r);}
 }
});
test('V17 map toolbar keeps scopes, search/filter entry and active-context clearing in the measured map chrome',async()=>{
 const h=createHarness(),calls=[];h.stubs['src/ui/system/tokens.ts'].sys.space.md=12;
 h.stubs['react-native-reanimated'].__esModule=true;
 h.stubs['src/ui/system/ScreenChrome.tsx']={ChromeIconButton:h.host('ChromeIconButton')};
 const C=h.load('src/ui/v2/discovery/DiscoverySearchBar.tsx').DiscoverySearchBar;
 const r=await mount(C,{where:'Novi Sad · časovi',modes:React.createElement('Scopes'),chips:React.createElement('QuickCriteria'),below:React.createElement('Notice'),
  onBack:()=>calls.push('back'),onClearWhere:()=>calls.push('clear'),filters:{count:2,onPress:()=>calls.push('filters')},
  onLayout:bottom=>calls.push(['layout',bottom]),onSearchLayout:bottom=>calls.push(['search-layout',bottom])});
 try{
  assert.equal(nodes(r,n=>n.type==='Scopes').length,1);assert.equal(nodes(r,n=>n.type==='QuickCriteria').length,1);
  const row=nodes(r,n=>n.props.testID==='discovery-search-row')[0];
  const stack=nodes(r,n=>n.props.testID==='discovery-search-stack')[0];
  assert.equal(row.findAllByType('Scopes').length,1);assert.equal(row.findAllByType('QuickCriteria').length,0);
  assert.equal(stack.findAllByType('Notice').length,0,'notices remain outside the measured chrome');
  await RTR.act(async()=>{row.props.onLayout({nativeEvent:{layout:{y:0,height:130.2}}});stack.props.onLayout({nativeEvent:{layout:{y:0,height:184.2}}});});
  assert.deepEqual(calls,[['search-layout',143],['layout',197]]);
  await press(nodes(r,n=>n.props.testID==='filters-button')[0]);await press(target(r,'Uklonite pretragu ili mesto'));await press(target(r,'Nazad'));
  assert.deepEqual(calls.slice(2),['filters','clear','back']);
  assert.equal(nodes(r,n=>n.props.testID==='discovery-search-context')[0].props.numberOfLines,undefined,'context wraps instead of disappearing at a fixed line limit');
 }finally{await unmount(r);}
});
test('UX02 empty ForMe state has distinct show-all and work-profile exits',async()=>{const m=createHarness();m.stubs['src/ui/system/StateView.tsx']={StateView:m.host('StateView')};m.stubs['src/ui/v2/QuietReadState.tsx']={QuietReadState:m.host('QuietReadState')};m.stubs['src/ui/system/Skeleton.tsx']={SkeletonList:m.host('SkeletonList')};const C=m.load('src/ui/v2/discovery/DiscoveryListState.tsx').DiscoveryListState;let all=0,profile=0;const r=await mount(C,{state:{kind:'forMe',onShowAll:()=>all++,onWorkProfile:()=>profile++},clearAllLabel:'Očistite'});const state=nodes(r,n=>n.type==='StateView')[0];assert.equal(state.props.primary.label,'Prikažite sve zadatke');assert.equal(state.props.quiet.label,'Otvorite radni profil');state.props.primary.onPress();state.props.quiet.onPress();assert.deepEqual([all,profile],[1,1]);await unmount(r);});
test('Zadaci: when the default "Na lokaciji" is the only condition, the empty state shows remote work too instead of a no-op reset',async()=>{const m=createHarness();m.stubs['src/ui/system/StateView.tsx']={StateView:m.host('StateView')};m.stubs['src/ui/v2/QuietReadState.tsx']={QuietReadState:m.host('QuietReadState')};m.stubs['src/ui/system/Skeleton.tsx']={SkeletonList:m.host('SkeletonList')};const C=m.load('src/ui/v2/discovery/DiscoveryListState.tsx').DiscoveryListState;let both=0;const r=await mount(C,{state:{kind:'filtered',onsite:true,onClear:()=>both++},clearAllLabel:'Poništite filtere'});const state=nodes(r,n=>n.type==='StateView')[0];assert.equal(state.props.title,'Nema zadataka na lokaciji');assert.equal(state.props.primary.label,'Prikažite i zadatke na daljinu');state.props.primary.onPress();assert.equal(both,1);await unmount(r);
 const src=fs.readFileSync(path.join(ROOT,'src/ui/v2/DiscoveryPresentation.tsx'),'utf8');assert.match(src,/const onlyOnsite = view\.where === 'onsite' && conditionCount === 1;/);assert.match(src,/const showBothModes = \(\) => toggle\(\{ where: 'any' \}\);/);});


// Reproduce the exact legacy 5,001-task boundary through the current P6
// owner/decoder. This tests keyset continuation locally, not hosted Auth/RLS.
test('P6 PAGE traverses 5,001 public items through 101 bounded 50-item requests without legacy cap', async () => {
 const total=5001, pageSize=50, calls=[]; let offset=0, prior=null;
 const key='2'.repeat(32),scopeKey='3'.repeat(32),a=anchor(key);
 const item=n=>({id:id(total-n),revision:1,sortAt:instant,publishedAt:instant,title:'Pomoć '+n,category:'Pomoć',
  status:'PUBLISHED',urgent:false,scheduleKind:'FLEXIBLE',startsAt:null,endsAt:null,executionLocationMode:'REMOTE',
  taskCountryCode:'RS',taskTimezone:'Europe/Belgrade',verifiedIdentityRequired:false,approximateCity:null,approximateArea:null,pin:null,
  requiredSlots:1,coveredSlots:0,requiredSkills:[],requiredTools:[],requiredVehicles:[],requiredLicenses:[],minimumExperienceYears:null,
  priceMode:'OFFERS',requesterPriceRsd:null,priceBasis:null,requesterProfileId:id(6001),responseDeadline:null,
  acceptsApplications:true,publicTopology:null,criticalConditions:[]});
 const o=owner(async req=>{
  assert.equal(req.mode,'PAGE');assert.equal(req.limit,pageSize);assert.deepEqual(req.scope,{kind:'ALL'});
  assert.deepEqual(req.anchor,prior===null?null:a);
  assert.deepEqual(req.after,prior);
  const start=offset,end=Math.min(total,start+pageSize),items=Array.from({length:end-start},(_,i)=>item(start+i));
  offset=end;const hasMore=end<total;
  const cursor=hasMore?{scopeKey,section:0,sortAt:instant,id:items[items.length-1].id}:null;
  prior=cursor;calls.push({start,end,hasMore});
  return {version:'DISCOVERY_V1',mode:'PAGE',asOf:instant,filterKey:key,anchor:a,items,hasMore,nextCursor:cursor,
   counts:{kind:'exact_live',observedAt:instant,mapped:total,listed:total,inArea:0,withoutPoint:total,undated:total},
   availability:{hasKnownWorkMode:true,hasKnownSchedule:true,priceModes:['OFFERS']}};
 });
 o.begin(filter(),{kind:'ALL'},pageSize);
 assert.equal((await o.firstPage()).kind,'applied');
 for(let i=0;i<100;i++)assert.equal((await o.nextPage()).kind,'applied',`page ${i+2}`);
 const snap=o.snapshot();
 assert.equal(snap.page.items.length,total);assert.equal(new Set(snap.page.items.map(x=>x.id)).size,total);
 assert.equal(snap.page.counts.listed,total);assert.equal(snap.page.hasMore,false);
 assert.equal(calls.length,101);assert.equal(calls.at(-1).end,total);
 assert.deepEqual(await o.nextPage(),{kind:'noop',reason:'NO_MORE'});
 o.retire();
});

test('mixed tasks are one identity in either work filter, with their physical point retained',()=>{
 const {matchesWorkMode,workMode,publicPoint,publicArea,remoteDiscoveryScope}=h.load('src/data/marketplaceView.ts');
 // The harness supplies only inert native styles. TaskFace's actual module
 // creates its title style at import time, so provide its expected token shape.
 h.stubs['src/ui/system/tokens.ts'].sys.type.cardTitle={fontWeight:'600'};
 const {taskPlace}=h.load('src/ui/v2/TaskFace.tsx');
 const physical={id:id(801),naslov:'Časovi francuskog',podrucjeTekst:'Novi Sad',uslovi:[],
  detalji:{rezimLokacije:'STATIONARY',geografija:{mode:'STATIONARY',start:{city:'Novi Sad'}}},priblizno:{lat:45.25,lng:19.84}};
 const mixed={...physical,id:id(802),detalji:{...physical.detalji,geografija:{...physical.detalji.geografija,acceptsRemote:true}}};
 const remote={...physical,id:id(803),podrucjeTekst:'Na daljinu',priblizno:null,detalji:{rezimLokacije:'REMOTE',geografija:{mode:'REMOTE'}}};
 const all=[physical,mixed,remote];
 assert.deepEqual(all.filter(x=>matchesWorkMode(x,'remote')).map(x=>x.id),[mixed.id,remote.id]);
 assert.deepEqual(all.filter(x=>matchesWorkMode(x,'onsite')).map(x=>x.id),[physical.id,mixed.id]);
 assert.equal(workMode(mixed),'onsite');assert.equal(publicArea(mixed),'Novi Sad');
 assert.equal(taskPlace(mixed).text,'Novi Sad · ili na daljinu');
 assert.deepEqual(all.filter(x=>publicPoint(x)).map(x=>x.id),[physical.id,mixed.id]);
 const remoteView=remoteDiscoveryScope({...initialMarketplaceView(),where:'remote',place:'Niš',area:[21,43,22,44]});
 assert.equal(remoteView.place,null);assert.equal(remoteView.area,null);
});
