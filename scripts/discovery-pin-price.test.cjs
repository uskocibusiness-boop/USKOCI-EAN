'use strict';
// Owner, 25.11.2026 („Dozvoli cenu na pinu“): a task pin shows its price from the list item with the same ID and the same public point.
const test=require('node:test'),assert=require('node:assert/strict');
const {createHarness,React,RTR,mount,unmount}=require('./ux-component-harness.cjs');
const h=createHarness();
const {discoveryV1PinPrice:price}=h.load('src/data/discoveryV1ServerMarkerPresentation.ts');
const ID='00000000-0000-4000-8000-000000000001';
const marker=(over={})=>({kind:'TASK',key:`task:${ID}`,taskId:ID,point:{lat:45.25,lng:19.84},...over});
const item=(over={})=>({id:ID,rezimLokacije:'STATIONARY',priblizno:{lat:45.25,lng:19.84},rezimCene:'MY_PRICE',osnovaCene:'TOTAL',
  ponudjenaCena:{iznos:3000,valuta:'RSD',prikaz:'3.000 RSD'},...over});
test('map price uses the same explicit basis as the task card',()=>{
  assert.equal(price(marker(),item()),'3.000 RSD ukupno');
  assert.equal(price(marker(),item({osnovaCene:'HOURLY',ponudjenaCena:{iznos:800,valuta:'RSD',prikaz:'800 RSD'}})),'800 RSD/sat po osobi');
});
test('a task waiting for offers says Ponude',()=>{assert.equal(price(marker(),item({rezimCene:'OFFERS',ponudjenaCena:undefined})),'Ponude');});
test('no price without the same task, the same point or a valid amount',()=>{
  assert.equal(price(marker(),undefined),null);
  assert.equal(price(marker({taskId:'other'}),item()),null);
  assert.equal(price(marker({point:{lat:44.8,lng:20.4}}),item()),null);
  assert.equal(price(marker({kind:'PLACE'}),item()),null);
  assert.equal(price(marker(),item({ponudjenaCena:{iznos:-5,valuta:'RSD',prikaz:''}})),null);
  assert.equal(price(marker(),item({ponudjenaCena:{iznos:30,valuta:'EUR',prikaz:'30 EUR'}})),null);
  assert.equal(price(marker(),item({osnovaCene:null})),null);
  assert.equal(price(marker(),item({ponudjenaCena:{iznos:3000,valuta:'RSD',prikaz:'8.000 RSD'}})),null);
});

test('FA-056: a price per person and a whole-job price stay distinguishable',()=>{
  assert.equal(price(marker(),item({osnovaCene:'PER_PERSON',ponudjenaCena:{iznos:1500,valuta:'RSD',prikaz:'1.500 RSD'}})),'1.500 RSD po osobi');
  assert.equal(price(marker(),item({osnovaCene:'TOTAL',ponudjenaCena:{iznos:1500,valuta:'RSD',prikaz:'1.500 RSD'}})),'1.500 RSD ukupno');
});

test('a PAGE price change updates only price text, not the native bucket source; selected exact price stays current',async()=>{
  const layerHarness=createHarness({
    '@maplibre/maplibre-react-native':{GeoJSONSource:'GeoJSONSource',Layer:'Layer'},
    'src/data/discoveryV1Trace.ts':{traceDiscoveryV1:()=>{}},
  });
  const {DiscoveryV1ServerMarkerLayer,SERVER_MARKER_SOURCE_ID,SERVER_PRICE_SOURCE_ID,SERVER_SELECTED_SOURCE_ID}=
    layerHarness.load('src/ui/v2/discovery/DiscoveryV1ServerMarkerLayer.tsx');
  const selected=marker();
  const shown=(amount)=>item({ponudjenaCena:{iznos:amount,valuta:'RSD',prikaz:`${amount.toLocaleString('de-DE')} RSD`}});
  const first=shown(3000),changed=shown(5000),presses=[];
  const props={markers:[selected],selectedKey:null,items:[first],selectedTask:null,onSelect:value=>presses.push(value.key)};
  const renderer=await mount(DiscoveryV1ServerMarkerLayer,props);
  const source=id=>renderer.root.findAllByType('GeoJSONSource').find(node=>node.props.id===id);
  const geometry=source(SERVER_MARKER_SOURCE_ID).props.data;
  assert.equal(JSON.parse(source(SERVER_PRICE_SOURCE_ID).props.data).features[0].properties.price,'3.000 RSD ukupno');
  await RTR.act(async()=>{renderer.update(React.createElement(DiscoveryV1ServerMarkerLayer,{...props,items:[changed]}));});
  assert.equal(source(SERVER_MARKER_SOURCE_ID).props.data,geometry,'price-only PAGE update must not replace all native pins');
  assert.equal(JSON.parse(source(SERVER_PRICE_SOURCE_ID).props.data).features[0].properties.price,'5.000 RSD ukupno');
  source(SERVER_PRICE_SOURCE_ID).props.onPress({stopPropagation(){},nativeEvent:{features:[{properties:{key:selected.key}}]}});
  assert.deepEqual(presses,[selected.key],'the price label selects its current public marker');
  await RTR.act(async()=>{renderer.update(React.createElement(DiscoveryV1ServerMarkerLayer,{...props,items:[changed],
    selectedKey:selected.key,selectedTask:{key:selected.key,item:changed}}));});
  assert.equal(source(SERVER_MARKER_SOURCE_ID).props.data,geometry,'selection must not replace bulk geometry');
  assert.equal(JSON.parse(source(SERVER_SELECTED_SOURCE_ID).props.data).properties.selectedPrice,'5.000 RSD ukupno');
  await unmount(renderer);
});

test('the same MAP buckets in a different response order keep identical native pin and price sources',async()=>{
  const layerHarness=createHarness({
    '@maplibre/maplibre-react-native':{GeoJSONSource:'GeoJSONSource',Layer:'Layer'},
    'src/data/discoveryV1Trace.ts':{traceDiscoveryV1:()=>{}},
  });
  const {DiscoveryV1ServerMarkerLayer,SERVER_MARKER_SOURCE_ID,SERVER_PRICE_SOURCE_ID}=
    layerHarness.load('src/ui/v2/discovery/DiscoveryV1ServerMarkerLayer.tsx');
  const first=marker(), secondId='00000000-0000-4000-8000-000000000002';
  const second={...marker(),key:`task:${secondId}`,taskId:secondId,point:{lat:45.26,lng:19.85}};
  const props={markers:[first,second],selectedKey:null,items:[item(),item({id:secondId,priblizno:second.point})],
    selectedTask:null,onSelect:()=>{}};
  const renderer=await mount(DiscoveryV1ServerMarkerLayer,props);
  const source=id=>renderer.root.findAllByType('GeoJSONSource').find(node=>node.props.id===id);
  const geometry=source(SERVER_MARKER_SOURCE_ID).props.data, prices=source(SERVER_PRICE_SOURCE_ID).props.data;
  await RTR.act(async()=>{renderer.update(React.createElement(DiscoveryV1ServerMarkerLayer,{...props,markers:[second,first]}));});
  assert.equal(source(SERVER_MARKER_SOURCE_ID).props.data,geometry,'a reordered MAP read must not replace every native pin');
  assert.equal(source(SERVER_PRICE_SOURCE_ID).props.data,prices,'unchanged price labels must stay stable too');
  await unmount(renderer);
});
