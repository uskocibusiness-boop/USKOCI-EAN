import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewFacts,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,envelope,ref} from './dialogue.mts'
import {assertSchema} from './schema.mts'

const worker:InterviewInput={...base,role:'WORKER',businessEnabled:true,text:'Uređujem ponude na daljinu.'}
const online=(name:string)=>({ref:ref(name),newLevels:[],modes:['REMOTE'],capacity:'PRIVATE'})
const math=online('Matematika za osnovnu školu')
const proof=online('Lektura tekstova')
const chess=online('Časovi šaha')
const english=online('Časovi engleskog jezika')
const bio='Držim časove matematike na daljinu.'
const wire=(profile:object|null,reply='Pogledajte radni profil.')=>({intent:'OFFER',profile,status:'READY',reply})
const schemaOf=(facts?:InterviewFacts)=>modelRequest({...worker,facts}).request.generationConfig.responseJsonSchema as any

async function decide(facts:InterviewFacts|undefined,profile:object|null,reply?:string) {
  let calls=0
  const result=await runInterview({...worker,facts},async request=>{
    calls++
    const data=wire(profile,reply)
    assertSchema(request.generationConfig.responseJsonSchema,data)
    return envelope(data)
  },undefined,undefined,()=>assert.fail('unexpected repair'))
  assert.equal(calls,1)
  assert.equal(result.status,'READY')
  return result.facts
}

test('in a multi-offer edit the output contract asks about removals before additions, while an aside stays possible',async()=>{
  const first=await decide(undefined,{services:[math],bio:{action:'WRITE',text:bio}})
  const pair=await decide(first,{services:[{...proof,replaceIndex:null}],bio:null})
  const schema=schemaOf(pair)
  const profile=schema.properties.profile
  assert.equal('removeIndices' in schemaOf().properties.profile.properties,false)
  assert.throws(()=>assertSchema(schema,wire({services:[],bio:null})),/missing removeIndices/)
  assert.equal(Object.keys(profile.properties)[0],'removeIndices')
  assert.ok(profile.required.includes('removeIndices'))
  assert.throws(()=>assertSchema(schema,wire({removeIndices:[2],services:[],bio:null})),/range/)
  assertSchema(schema,{intent:'TALK',profile:null,status:'ASK',reply:'Kako mogu da pomognem?'})
  const unchanged=await decide(pair,{removeIndices:[],services:[],bio:null})
  assert.deepEqual(unchanged.services,pair.services)
  assert.equal(unchanged.bio,bio)
})

test('the decision, never its prose, removes one row and preserves the other mode, declaration and bio',async()=>{
  const first=await decide(undefined,{services:[math],bio:{action:'WRITE',text:bio}})
  const pair=await decide(first,{services:[{...proof,replaceIndex:null}],bio:null})
  const reply='Uklonjena je druga ponuda.'
  const unchanged=await decide(pair,null,reply)
  const echoed=await decide(pair,{removeIndices:[],services:[{...math,replaceIndex:0}],bio:null},reply)
  assert.deepEqual(echoed.services,pair.services)
  const removed=await decide(pair,{removeIndices:[1],services:[],bio:null},reply)
  assert.deepEqual(unchanged.services,pair.services)
  assert.deepEqual(removed.services,first.services)
  assert.equal(removed.bio,bio)
  assert.deepEqual(pair.services.map(s=>s.label),[math.ref,proof.ref])
})

test('keeping one offer, adding another and replacing a row have distinct effects across successive requests',async()=>{
  const three=await decide(undefined,{services:[math,proof,chess],bio:{action:'SKIP'}})
  const kept=await decide(three,{removeIndices:[2,0]})
  assert.deepEqual(kept.services,[three.services[1]])
  const more=await decide(kept,{services:[{...math,replaceIndex:null}]})
  assert.deepEqual(more.services.map(s=>s.label),[proof.ref,math.ref])
  const changed=await decide(more,{removeIndices:[],services:[{...english,replaceIndex:1}]})
  assert.deepEqual(changed.services.map(s=>s.label),[proof.ref,english.ref])
  const only=await decide(changed,{removeIndices:[0],services:[{...chess,replaceIndex:1}]})
  assert.deepEqual(only.services,[three.services[2]])
  assert.equal(only.bioSkipped,true)
  assert.equal(three.services.length,3)
})

test('withdrawing only one of two modes retains the service, and dropping the last on-site mode retires its area',async()=>{
  const both={...math,modes:['ON_SITE','REMOTE']}
  const pair=await decide(undefined,{services:[both,proof],places:['Pančevo'],bio:{action:'SKIP'}})
  const remaining=await decide(pair,{removeIndices:[],services:[{replaceIndex:0,modes:['REMOTE']}]})
  assert.deepEqual(remaining.services.map(s=>s.label),[math.ref,proof.ref])
  assert.deepEqual(remaining.services[0]!.modes,['REMOTE'])
  assert.equal(remaining.services[0]!.capacity,'PRIVATE')
  assert.equal(remaining.areas,undefined)
  assert.equal(remaining.territoryIds,undefined)
})
