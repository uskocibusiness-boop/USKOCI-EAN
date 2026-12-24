import assert from 'node:assert/strict'
import test from 'node:test'
import type { Confirmed, Draft, PendingTurn, Turn } from '../../src/interview/models.ts'
import { automaticStop, expiredMapTurn, inlinePointTurn, mapQuestionAt, visibleAfterMap, pointProgress, choosePoint } from '../../src/interview/point-flow.ts'
import { restoredOutcome, verifiedTurn, visibleTurns } from '../../src/interview/recovery.ts'
import { turnReceipt, withoutSearch } from '../../src/interview/submit.ts'

const packet:PendingTurn={role:'NEED',requestId:'a',draftId:'demo',version:0,text:'Primer 3, Novi Sad',
  locationAllowed:true,inlineLookup:true,mapAck:true}
const turn:Turn={requestId:packet.requestId,version:0,state:'DONE',at:'',text:packet.text,
  reply:'',mapAck:true,placesChanged:true}
const {requestId:turnId}=packet
const reading={placeId:'gn:3194360',city:'Novi Sad',area:'Futog',resolutionId:'proof',
  latitude:45.24,longitude:19.71,privateLabel:'Primer 3'}
const point:Confirmed={...reading,confirmed:true}
const draft:Draft={id:packet.draftId,role:'NEED',market:'RS',version:1,stage:'ASK',updatedAt:'',resultId:null,
  baseProfileVersion:null,missing:['pin'],points:[],pointHints:[],mediaIds:[],turns:[turn],
  facts:{services:[{id:'paint',label:'Krečenje',modes:['ON_SITE']}],locations:['Novi Sad'],
    mapRequest:{turnId,queries:[packet.text],suggestions:[reading]},mapNext:{turnId,topic:'time'}}}

test('purging a verified suggestion leaves its own manual row without an automatic city pin',()=>{
  const expired={...draft,facts:{...draft.facts,mapRequest:undefined}}
  assert.equal(inlinePointTurn(expired),turnId)
  assert.equal(automaticStop(expired,[null]),undefined)
  assert.equal(expiredMapTurn({...expired,facts:{...expired.facts,mapNext:undefined}}),undefined)
  const changed={...expired,turns:[turn,{...turn,requestId:'b'}]}
  assert.equal(inlinePointTurn(changed),undefined)
  const topic={turnId:'b',topic:'time'}
  const updated={...changed,facts:{...expired.facts,mapNext:topic,locationChange:{turnId:'b',stops:[1]}}}
  assert.equal(inlinePointTurn(updated),'b')
  assert.equal(expiredMapTurn({...updated,facts:{...updated.facts,locationChange:{turnId:'a',stops:[1]}}}),undefined)
  const aside={...expired,turns:[turn,{...turn,mapAck:undefined,requestId:'b',placesChanged:false,reply:'U porukama.'}]}
  assert.equal(inlinePointTurn({...aside,facts:{...aside.facts,mapNext:topic,showPointsAt:turnId}}),turnId)
})

test('a purged READY move belongs to its own map answer, never to the old reply or a guessed centre',()=>{
  const previous:Turn={...turn,mapAck:undefined,reply:'Prethodno mesto.'}
  const change:Turn={...turn,requestId:'b',text:'Nova adresa i termin.'}
  const updated:Draft={...draft,version:3,stage:'READY',missing:[],turns:[previous,change],
    facts:{...draft.facts,mapRequest:undefined,mapNext:undefined,locationChange:{turnId:'b',stops:[1]}}}
  assert.equal(expiredMapTurn(updated),'b')
  assert.equal(inlinePointTurn(updated),'b')
  assert.equal(automaticStop(updated,[null]),undefined)
  assert.equal(expiredMapTurn({...updated,points:[point]}),undefined)
  assert.equal(expiredMapTurn({...updated,facts:{...updated.facts,mapRequest:draft.facts.mapRequest}}),undefined)
  assert.equal(expiredMapTurn({...updated,facts:{...updated.facts,locationChange:undefined}}),undefined)
  assert.equal(expiredMapTurn({...updated,turns:[...updated.turns,{...change,requestId:'c'}]}),undefined)
  assert.equal(expiredMapTurn({...updated,turns:[change,previous]}),undefined)
})

test('a mapped reply needs an attested NEED turn and an opted-in sender, except read-only watchers',async()=>{
  assert.equal(restoredOutcome(draft,packet)?.state,'DONE')
  assert.equal(verifiedTurn(draft,packet,'DONE'),true)
  for(const changed of [{mapAck:undefined},{placesChanged:false},{reply:null},{reply:' '},{reply:'U redu.'}]){
    const broken={...draft,turns:[{...turn,...changed}]}
    assert.equal(verifiedTurn(broken,packet,'DONE'),false)
    assert.equal(restoredOutcome(broken,packet),undefined)
  }
  assert.equal(verifiedTurn({...draft,role:'WORKER'},{...packet,role:'WORKER'},'DONE',true),false)
  const manual=withoutSearch(packet)
  assert.deepEqual(manual,{draftId:'demo',requestId:'a',version:0,role:'NEED',text:packet.text})
  assert.equal(verifiedTurn(draft,manual,'DONE'),false)
  assert.equal(verifiedTurn(draft,manual,'DONE',true),true)
  assert.equal(verifiedTurn(draft,{...packet,chatMediaIds:['other']},'DONE'),false)
  for(const lost of [true,false]){
    let sends=0,status=0
    const receipt=await turnReceipt({
      session:async()=>({user:{id:'u'},access_token:'test'}),
      send:async()=>{sends++;if(lost)throw Error();return {state:'DONE',id:draft.id,draft}},
      status:async()=>{status++;return {state:'DONE',id:draft.id}},
      get:async()=>draft,
      failure:(code,uncertain)=>({code,uncertain}),
    },'u',packet,()=>true,'send')
    assert.equal(receipt.state,'DONE')
    assert.equal(sends,1)
    assert.equal(status,Number(lost))
  }
})

test('the map is only a proposal and its follow-up waits for the entire route to be saved',()=>{
  assert.equal(inlinePointTurn(draft),turnId)
  const flow=pointProgress(draft)
  assert.deepEqual(flow.points,[null])
  assert.deepEqual(choosePoint(draft,{...flow,index:0},point)?.save,[point])
  const afterMap={turnId,reply:'Koji termin Vam odgovara?'}
  const next={...draft,version:2,facts:{...draft.facts,mapRequest:undefined,mapNext:undefined,afterMap}}
  assert.equal(inlinePointTurn(next),undefined)
  assert.equal(mapQuestionAt(next,turn,visibleAfterMap(next,false)),undefined)
  const saved={...next,points:[point]}
  assert.equal(inlinePointTurn(saved),turnId)
  assert.equal(mapQuestionAt(saved,turn,visibleAfterMap(saved,false)),afterMap.reply)
  assert.equal(mapQuestionAt(saved,turn,visibleAfterMap(saved,true)),undefined)
  const history={...turn,afterMapReply:afterMap.reply}
  const renewed={...draft,turns:[history],facts:{...draft.facts,mapRequest:{...draft.facts.mapRequest!,turnId:'b'}}}
  assert.equal(inlinePointTurn(renewed),undefined)
  assert.equal(mapQuestionAt(renewed,history,undefined),afterMap.reply)
  const replacement={...renewed,turns:[history,{...turn,requestId:'b'}]}
  assert.equal(inlinePointTurn(replacement),'b')
  assert.equal(inlinePointTurn({...saved,turns:replacement.turns}),'b')
  assert.equal(inlinePointTurn({...saved,turns:[turn,{...turn,requestId:'b',mapAck:undefined,reply:'U redu.'}]}),'b')
  const failure:Turn={...turn,requestId:'old',reply:null,state:'FAILED',mapAck:undefined,placesChanged:false}
  const retried={...turn,repeatOf:'old'}
  assert.deepEqual(visibleTurns({...draft,turns:[failure,retried]}),[retried])
})
