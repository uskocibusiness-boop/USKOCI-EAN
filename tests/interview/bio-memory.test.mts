import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {fitHistory} from '../../supabase/functions/_shared/interview/transport.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const offer={ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE'],capacity:'PRIVATE'}
const actor:InterviewInput={...base,role:'WORKER',businessEnabled:true,text:'Držim privatne časove engleskog na daljinu.'}
const text='Držim privatne časove engleskog jezika.'
const update=async(input:InterviewInput,profile:unknown)=>runInterview(input,async req=>
  envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    {intent:'OFFER',status:'READY',reply:'Pogledajte profil.',profile})))

test('only an explicit SKIP survives a fresh worker context without the declining message',async()=>{
  const first=await update(actor,{services:[offer],bio:{action:'SUGGEST',text}})
  const skipped=await update({...actor,text:'Preskočite opis.',facts:first.facts},{services:[],bio:{action:'SKIP'}})
  const reopened=JSON.parse(JSON.stringify(skipped.facts))
  assert.equal(reopened.bioSkipped,true)
  assert.equal(reopened.bio,undefined)
  assert.equal(reopened.bioSuggestion,undefined)
  assert.equal(first.facts.bioSuggestion,text)
  assert.equal(contextOf(modelRequest({...actor,facts:first.facts}).request).known.bioSkipped,undefined)
  const changed=await update({...actor,text:'Sada radim kao trgovac.',facts:reopened},
    {services:[{replaceIndex:0,capacity:'BUSINESS'}]})
  assert.equal(changed.facts.services[0]?.capacity,'BUSINESS')
  for (const count of [0,20]) {
    const history=Array.from({length:count},(_,i)=>[
      {role:'user' as const,text:'Dopuna '+i+' večeras'.repeat(125)},
      {role:'assistant' as const,text:'U redu.'},
    ]).flat()
    const request=modelRequest({...actor,text:'Šta još mogu da dodam?',facts:changed.facts,history}).request
    const cold=contextOf(fitHistory(request).request)
    const measured=contextOf(fitHistory(request,0,4000).request)
    assert.equal(cold.known.bioSkipped,true)
    assert.deepEqual(cold.known,measured.known)
    if (count) assert.ok(cold.history.length<history.length)
  }
  const need=modelRequest({...base,role:'NEED',text:'Trebaju mi časovi.',facts:{...reopened,services:[]}})
  assert.doesNotMatch(JSON.stringify(need.request.contents),/bioSkipped/)
})

test('declining a new version keeps an existing bio, later explicit choices supersede the private decision',async()=>{
  const first=await update(actor,{services:[offer],bio:{action:'WRITE',text}})
  const declined=await update({...actor,text:'Ne menjajte opis.',facts:{...first.facts,bioSuggestion:'Nova verzija.'}},
    {services:[],bio:{action:'SKIP'}})
  assert.equal(declined.facts.bio,text)
  assert.equal(contextOf(modelRequest({...actor,facts:declined.facts}).request).known.bioSkipped,true)
  const again={...actor,facts:declined.facts}
  const suggestion=await update({...again,text:'Ipak predložite opis.'},{bio:{action:'SUGGEST',text:'Kratak opis.'}})
  const accepted=await update({...actor,text:'Prihvatam.',facts:suggestion.facts},{services:[],bio:{action:'ACCEPT'}})
  const written=await update({...again,text:'Upišite drugi opis.'},{bio:{action:'WRITE',text:'Drugi opis.'}})
  const cleared=await update({...again,text:'Obrišite opis.'},{clear:['bio']})
  assert.equal(accepted.facts.bio,'Kratak opis.')
  assert.equal(written.facts.bio,'Drugi opis.')
  assert.equal(cleared.facts.bio,undefined)
  for(const result of [suggestion,accepted,written,cleared]) assert.equal('bioSkipped' in result.facts,false)
})
