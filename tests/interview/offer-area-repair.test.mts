import assert from 'node:assert/strict'
import test from 'node:test'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'

async function split() {
  const input={...base,role:'WORKER' as const,businessEnabled:true,text:'Fizička pomoć u Novom Sadu. Časovi engleskog u Srbiji, radim privatno.'}
  const site=(label:string,area:string)=>({ref:ref(label),newLevels:[],modes:['ON_SITE'],capacity:'PRIVATE',places:[area]})
  const a=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    {intent:'OFFER',status:'READY',reply:'Pogledajte profil.',missing:[],services:[site('Fizička pomoć','Novi Sad'),site('Časovi engleskog jezika','Srbija')]})))
  assert.deepEqual(a.facts.services.map(row=>row.areas),[['Novi Sad'],['Srbija']])
  return {...input,text:'Fizičku pomoć sada nudim i u Kikindi i u zapadnoj Srbiji.',facts:a.facts}
}
test('a clarification about a new on-site service keeps the two previous areas and uses a single registered locality',async()=>{
  const input={...await split(),text:'Berem voće privatno u mestu Bela Crkva u Južnobanatskom okrugu.'}
  const service={replaceIndex:null,ref:ref('Berba voća'),newLevels:[],modes:['ON_SITE'],capacity:'PRIVATE'}
  const candidate={...first,services:[{...service,places:['Bela Crkva (Nepotpun naziv)']}]}
  const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,candidate)),
    undefined,undefined,()=>async req=>{
      const {correction}=contextOf(req)
      const names=correction.areaChoices.map((path:string[])=>path[0])
      assert.deepEqual([...names].sort(),['Bela Crkva (Krupanj)','Bela Crkva (naselje)'])
      const schema=req.generationConfig.responseJsonSchema
      assert.doesNotMatch(JSON.stringify(req),/Nepotpun naziv/)
      assert.throws(()=>checkedDecision(schema,candidate))
      assert.throws(()=>checkedDecision(schema,{...first,services:[{replaceIndex:0,places:['Južnobanatski okrug']}]}))
      return envelope(checkedDecision(schema,{...first,services:[{...service,places:['Bela Crkva (naselje)']}]}))
    })
  assert.deepEqual(result.facts.services.map(s=>s.areas),[['Novi Sad'],['Srbija'],['Bela Crkva (naselje)']])
})

test('a different changed service may supply an unrelated new place during a correction',async()=>{
  const input=await split()
  const rows=[{replaceIndex:0,places:['Bela Crkva']},{replaceIndex:1,places:['Kikinda']}]
  const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...first,services:rows})),
    undefined,undefined,()=>async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
      {...first,services:[{replaceIndex:0,places:['Bela Crkva (Krupanj)']},rows[1]]})))
  assert.deepEqual(result.facts.services.map(row=>row.areas),[['Bela Crkva (Krupanj)'],['Kikinda']])
})

const first={intent:'OFFER',status:'READY',reply:'Pogledajte profil.',missing:[],
  services:[{replaceIndex:0,places:['Novi Sad','Kikinda','Zapadna Srbija']}]}
const asking={intent:'OFFER',status:'ASK',reply:'U kojim još mestima radite na zapadu?',missing:['places']}

test('repairing one area never offers another trade’s territory as a profile-wide selection',async()=>{
  const input=await split()
  const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,first)),
    undefined,undefined,()=>async req=>{
      const {known,correction}=contextOf(req)
      const profile=(req.generationConfig.responseJsonSchema as {properties:{profile:{properties:object}}}).properties.profile
      assert.equal('places' in profile.properties,false)
      assert.equal(known.places,undefined)
      assert.deepEqual(correction,{issue:'INVALID_COVERAGE',offerArea:{replaceIndex:0,places:['Novi Sad','Kikinda']}})
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...asking,services:[correction.offerArea]}))
    })
  assert.deepEqual(result.facts.services.map(row=>row.areas),[['Novi Sad','Kikinda'],['Srbija']])
  assert.equal(result.status,'ASK')
  assert.equal(result.reply,asking.reply)
  assert.deepEqual(input.facts.services.map(row=>row.areas),[['Novi Sad'],['Srbija']])
})

test('an additional offer retains only its own verified names during a correction',async()=>{
  const input={...await split(),text:'Radim i berbu voća u Subotici i na severu zemlje.'}
  const service={replaceIndex:null,ref:ref('Berba voća'),newLevels:[],modes:['ON_SITE'],capacity:'PRIVATE'}
  const candidate={...first,services:[{...service,places:['Subotica','Nejasna oblast']}]}
  const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,candidate)),
    undefined,undefined,()=>async req=>{
      const {correction}=contextOf(req)
      assert.deepEqual(correction.offerArea,{replaceIndex:null,places:['Subotica'],ref:service.ref})
      assert.doesNotMatch(JSON.stringify(req),/Nejasna oblast/)
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,
        {...asking,reply:'U kojim još mestima berete voće?',services:[{...service,...correction.offerArea}]}))
    })
  assert.deepEqual(result.facts.services.map(row=>row.areas),[['Novi Sad'],['Srbija'],['Subotica']])
})

test('changing a split profile to one common area cannot import its previous union into the retry',async()=>{
  const input={...await split(),text:'Od sada sve radim samo u Kikindi i još po okolini.'}
  const candidate={...first,services:[],replaceAllPlaces:['Kikinda','Nejasna okolina']}
  const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,candidate)),
    undefined,undefined,()=>async req=>{
      const {correction}=contextOf(req)
      assert.equal(correction.offerArea,undefined)
      const profile=(req.generationConfig.responseJsonSchema as {properties:{profile:{properties:{replaceAllPlaces:{items:{enum:string[]}}}}}}).properties.profile
      const places=profile.properties.replaceAllPlaces.items.enum
      assert.deepEqual(places,['Kikinda'])
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,
        {...asking,reply:'Koja mesta u okolini uključujete?',replaceAllPlaces:places}))
    })
  assert.deepEqual(result.facts.areas,['Kikinda'])
  assert.ok(result.facts.services.every(row=>!row.territoryIds))
})

test('a job and an independent area edit stay separate in a single turn',async()=>{
  const input={...await split(),text:'Fizički posao i u Bečeju, a u Somboru samo berem voće, privatno.'}
  const rows=[{replaceIndex:0,places:['Novi Sad','Bečej']},
    {replaceIndex:null,ref:ref('Berba voća'),newLevels:[],modes:['ON_SITE'],capacity:'PRIVATE',places:['Sombor']}]
  const result=await runInterview(input,async req=>{
    const wire=req.generationConfig.responseJsonSchema
    assert.throws(()=>checkedDecision(wire,{...first,places:['Sombor']}))
    assert.throws(()=>checkedDecision(wire,{...first,replaceAllPlaces:[]}))
    return envelope(checkedDecision(wire,{...first,services:rows}))
  })
  assert.deepEqual(result.facts.services.map(s=>s.areas),[['Novi Sad','Bečej'],['Srbija'],['Sombor']])
  assert.deepEqual(input.facts.services.map(s=>s.areas),[['Novi Sad'],['Srbija']])
})

test('an explicit reset is one operation even when only one scoped row remains',async()=>{
  const profile=await split()
  const initial=await runInterview(profile,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    {...first,services:[],removeIndices:[1]})))
  const input={...profile,facts:initial.facts,text:'Od sada sve svoje usluge pružam samo u Zrenjaninu.'}
  const updated=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    {...first,services:[],replaceAllPlaces:['Zrenjanin']})))
  assert.deepEqual(updated.facts.areas,['Zrenjanin'])
  assert.equal(updated.facts.services.length,1)
  assert.equal(updated.facts.services[0]?.areas,undefined)
  assert.equal(updated.facts.services[0]?.territoryIds,undefined)
})

test('conflicting scopes keep the uncommitted proposal in one model retry, without another global field',async()=>{
  const input={...await split(),text:'Fizički posao i u Bečeju, a u Somboru samo berem voće, privatno.'}
  const services=[{replaceIndex:0,places:['Novi Sad','Bečej']},
    {replaceIndex:null,ref:ref('Berba voća'),newLevels:[],modes:['ON_SITE'],capacity:'PRIVATE',places:['Sombor']}]
  const mixed={...first,replaceAllPlaces:['Novi Sad','Bečej'],services}
  let retries=0
  const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,mixed)),
    undefined,undefined,()=>async req=>{
      retries++
      const {correction,previousChanges,known}=contextOf(req)
      assert.equal(correction.reason,'AREA_CONFLICT')
      assert.deepEqual(previousChanges,{removeIndices:[],services,replaceAllPlaces:mixed.replaceAllPlaces})
      assert.equal(known.services.length,2)
      assert.deepEqual(known.services[0].places,['Novi Sad'])
      const schema=req.generationConfig.responseJsonSchema
      assert.throws(()=>checkedDecision(schema,mixed))
      assert.throws(()=>checkedDecision(schema,{...first,clear:['places'],services}))
      return envelope(checkedDecision(schema,{...first,services}))
    })
  assert.equal(retries,1)
  assert.deepEqual(result.facts.services.map(s=>s.areas),[['Novi Sad','Bečej'],['Srbija'],['Sombor']])
})
