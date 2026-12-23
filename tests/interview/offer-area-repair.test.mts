import assert from 'node:assert/strict'
import test from 'node:test'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'

async function split() {
  const input={...base,role:'WORKER' as const,businessEnabled:true,text:'Fizička pomoć u Novom Sadu. Časovi engleskog u Srbiji, radim privatno.'}
  const site=(label:string,area:string)=>({ref:ref(label),path:[],modes:['ON_SITE'],capacity:'PRIVATE',places:[area]})
  const a=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    {intent:'OFFER',status:'READY',reply:'Pogledajte profil.',missing:[],services:[site('Fizička pomoć','Novi Sad'),site('Časovi engleskog jezika','Srbija')]})))
  assert.deepEqual(a.facts.services.map(row=>row.areas),[['Novi Sad'],['Srbija']])
  return {...input,text:'Fizičku pomoć sada nudim i u Kikindi i u zapadnoj Srbiji.',facts:a.facts}
}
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
  const service={replaceIndex:null,ref:ref('Berba voća'),path:[],modes:['ON_SITE'],capacity:'PRIVATE'}
  const candidate={...first,services:[{...service,places:['Subotica','Nejasna oblast']}]}
  const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,candidate)),
    undefined,undefined,()=>async req=>{
      const {correction}=contextOf(req)
      assert.deepEqual(correction.offerArea,{replaceIndex:null,places:['Subotica']})
      assert.doesNotMatch(JSON.stringify(req),/Nejasna oblast/)
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,
        {...asking,reply:'U kojim još mestima berete voće?',services:[{...service,...correction.offerArea}]}))
    })
  assert.deepEqual(result.facts.services.map(row=>row.areas),[['Novi Sad'],['Srbija'],['Subotica']])
})

test('changing a split profile to one common area cannot import its previous union into the retry',async()=>{
  const input={...await split(),text:'Od sada sve radim samo u Kikindi i još po okolini.'}
  const candidate={...first,services:[],clear:['places'],places:['Kikinda','Nejasna okolina']}
  const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,candidate)),
    undefined,undefined,()=>async req=>{
      const {correction}=contextOf(req)
      assert.equal(correction.offerArea,undefined)
      const profile=(req.generationConfig.responseJsonSchema as {properties:{profile:{properties:{places:{items:{enum:string[]}}}}}}).properties.profile
      const places=profile.properties.places.items.enum
      assert.deepEqual(places,['Kikinda'])
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,
        {...asking,reply:'Koja mesta u okolini uključujete?',clear:['places'],places}))
    })
  assert.deepEqual(result.facts.areas,['Kikinda'])
  assert.ok(result.facts.services.every(row=>!row.territoryIds))
})
