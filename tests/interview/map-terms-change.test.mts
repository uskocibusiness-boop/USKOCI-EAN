import test from 'node:test'
import assert from 'node:assert/strict'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope,respond,task} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const slot=(hour:number)=>({kind:'FIXED_WINDOW',from:'2026-12-27T'+hour+':00',until:'2026-12-27T'+(hour+1)+':00'})
const change={time:slot(17),people:2,duration:{minutes:45}}
const input=async()=>({...base,requestId:'edit',locationAllowed:true,confirmedPlaces:1,mapAck:true,
  text:'Menjamo mesto na Izmišljena 44 u Novom Sadu, sad od 17 do 18, 45 minuta, dve osobe. Cena ista.',
  facts:(await respond({...task,time:slot(16),duration:{minutes:60}})).facts})
const turn=(changes:object|null,lookup:object|null)=>({intent:'REQUEST',status:'READY',task:changes,
  reply:{action:'SEARCH',next:'READY',changedStops:[1],stops:[{city:'Novi Sad',lookup}]}})
const hit={city:'Novi Sad',placeId:'gn:3194360',resolutionId:'proof',privateLabel:'Izmišljena 44',latitude:45.26,longitude:19.85,area:null}
for(const scenario of ['direct','repair','withdraw'] as const) {
  test('map and changed terms together, '+scenario,async()=>{
    const before=await input()
    const initial=structuredClone(before.facts)
    const lookup={phrase:'Izmišljena 44'}
    let search=0, calls=0
    const result=await runInterview(before,async r=>{
      calls++
      return envelope(checkedDecision(r.generationConfig.responseJsonSchema,turn(change,scenario==='direct'?lookup:null)))
    },undefined,async query=>{
      search++
      assert.equal(query,lookup.phrase+', Novi Sad')
      return hit
    },issue=>{
      assert.equal(issue.section,'mapStops')
      assert.equal(issue.reason,'MISSING_LOOKUP')
      assert.equal('previousChanges' in issue,false)
      return async r=>{
        calls++
        const current=contextOf(r)
        assert.equal(current.text,before.text)
        assert.deepEqual(current.known.time,slot(16))
        assert.deepEqual(current.previousChanges,Object.entries(change).map(([k,v])=>({[k]:v})))
        assert.equal('reply' in current.previousChanges,false)
        return envelope(checkedDecision(r.generationConfig.responseJsonSchema,turn(scenario==='withdraw'?null:change,lookup)))
      }
    })
    assert.equal(calls,scenario==='direct'?1:2)
    assert.equal(search,1)
    assert.equal(result.mapAck,true)
    assert.equal(result.status,'READY')
    assert.deepEqual(result.facts.locationChange?.stops,[1])
    assert.deepEqual(result.facts.price,initial.price)
    assert.deepEqual(result.facts.schedule,scenario==='withdraw'?initial.schedule:{
      kind:'FIXED_WINDOW',startsAt:'2026-12-27T16:00:00.000Z',endsAt:'2026-12-27T17:00:00.000Z',
    })
    assert.equal(result.facts.people,scenario==='withdraw'?1:2)
    assert.equal(result.facts.durationMinutes,scenario==='withdraw'?60:45)
    assert.deepEqual(before.facts,initial)
  })
}

test('a single revised stop keeps its own ordinal and accepts the matching public copy in the same decision',async()=>{
  const city='Novi Sad', phrase='Srebrni trg'
  for (const [count,stop] of [[2,2],[3,2],[2,1]] as const) {
    const {facts}=await respond({...task,title:'Krečenje kod Plavog trga',
      description:'Potrebno je okrečiti hodnik u zgradi kod Plavog trga.'})
    facts.locations=Array.from({length:count},()=>city)
    const title='Krečenje kod Srebrnog trga'
    const description='Potrebno je okrečiti hodnik u zgradi kod Srebrnog trga.'
    const text=(stop===2?'Druga':'Prva')+' stanica je Srebrni trg u Novom Sadu, ostalo je isto.'
    const changes={intent:'REQUEST',status:'READY',task:[{title,description:[description]}],
      reply:{action:'SEARCH',next:'READY',changedStops:[stop],
        stops:facts.locations.map((city,i)=>({city,lookup:i===stop-1?{phrase}:null}))}}
    let decisions=0,answers=0
    const queries:string[]=[]
    const result=await runInterview({...base,text,requestId:'edit',locationAllowed:true,mapAck:true,
      facts,confirmedPlaces:count,confirmedLocalities:facts.locations},async req=>{
      decisions++
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,changes))
    },undefined,async query=>{
      queries.push(query)
      return {...hit,privateLabel:phrase}
    },()=>assert.fail('no repair'),undefined,async outcome=>{
      answers++
      assert.deepEqual(outcome,{result:'found',stop,count,townKnown:true})
      return 'Proverite predlog.'
    })
    assert.equal(decisions,1)
    assert.equal(answers,1)
    assert.deepEqual(queries,[phrase+', '+city])
    assert.deepEqual(result.facts.locationChange?.stops,[stop])
    assert.equal(result.facts.title,title)
    assert.equal(result.facts.description,description)
    assert.equal(result.reply,'Proverite predlog.')
  }
})
