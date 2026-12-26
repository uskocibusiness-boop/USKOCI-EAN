import test from 'node:test'
import assert from 'node:assert/strict'
import {base,respond,task,envelope} from './dialogue.mts'
import {checkedDecision} from './schema.mts'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'

const ready=(await respond({...task,places:['Beograd','Beograd']})).facts
const original='Beograd', municipal='Zemun'
const previous='Samo odredište se menja, sada je kod Probnog trga u Novom Sadu.'
const controls=[
  // Same saved city, unambiguously different slot selected. Only these should keep the pin.
  ['echo',original,municipal,original,[2],previous,true],
  ['script',original,undefined,'Београд',[2],previous,true],
  // Even an identical name cannot repair an explicit reset of this slot.
  ['explicitCity',original,municipal,original,[1,2],'Menjam i polazište iz Zemuna u Beograd. Odredište je kod Probnog trga u Novom Sadu.',false],
  ['explicitMunicipality',municipal,original,municipal,[1,2],'Polazak menjam iz Beograda u Zemun. Odredište je kod Probnog trga u Novom Sadu.',false],
  // Different city or municipality is never an echo of the stored name.
  ['changedToCity',municipal,undefined,original,[1,2],'Umesto Zemuna sada krećemo iz Beograda i idemo do Probnog trga u Novom Sadu.',false],
  ['changedToMunicipality',original,undefined,municipal,[1,2],'Umesto Beograda sada krećemo iz Zemuna i idemo do Probnog trga u Novom Sadu.',false],
  ['changedButNotNumbered',municipal,undefined,original,[2],'Umesto Zemuna sada krećemo iz Beograda i idemo do Probnog trga u Novom Sadu.',false],
  ['differentMunicipality','Vračar',municipal,'Vračar',[2],previous,false],
  ['differentCity',original,'Kikinda',original,[2],previous,false],
  ['notExplicit',original,municipal,original,[],previous,false],
] as const

for(const [name,saved,registry,city,changedStops,text,kept] of controls)
 test('confirmed neighbour | '+name,async()=>{
   const input={...base,requestId:'edit',text,mapAck:true,locationAllowed:true,confirmedPlaces:2,
     ...(registry&&{confirmedLocalities:[registry,'Beograd']}),facts:{...ready,locations:[saved,'Beograd']}}
   const calls:string[]=[],outcomes:string[]=[]
   const result=await runInterview(input,async r=>envelope(checkedDecision(r.generationConfig.responseJsonSchema,{
     intent:'REQUEST',status:'READY',reply:{action:'SEARCH',next:'READY',changedStops:[...changedStops],
       stops:[{city,lookup:null},{city:'Novi Sad',lookup:{phrase:'Probnog trga'}}]}
   })),undefined,async q=>{
     calls.push(q)
     return {city:'Novi Sad',area:null,placeId:'gn:3194360',latitude:45.24,longitude:19.84,
       resolutionId:'new',privateLabel:'Probni trg'}
   },undefined,undefined,async outcome=>{
     outcomes.push(outcome.result+'-'+outcome.stop)
     return outcome.result==='found'?'Proverite odredište.':'Gde je nova stanica?'
   })
   assert.equal(calls.length,1)
   assert.equal(result.facts.mapRequest?.queries[0],null)
   assert.equal(result.facts.mapRequest?.suggestions?.[0],null)
   assert.equal(result.mapAck,undefined)
   if(kept){
     assert.equal(result.status,'READY')
     assert.deepEqual(result.facts.locationChange?.stops,[2])
     assert.equal(result.facts.locations?.[0],saved)
     assert.deepEqual(outcomes,['found-2'])
     assert.equal(result.facts.mapNext,undefined)
     assert.equal(result.facts.awaitingAddress,undefined)
   } else {
     assert.ok(result.facts.locationChange?.stops.includes(1))
     assert.deepEqual(outcomes,['clarify-1'])
     assert.ok(result.missing.includes('address'))
     assert.equal(result.facts.awaitingAddress,true)
   }
 })

test('two explicit replacements receive independent new proofs including the city previously used for the first stop',async()=>{
   const input={...base,requestId:'both',text:'Polazimo sada kod Probne škole u Beogradu, odredište je kod Probnog trga u Novom Sadu.',
     mapAck:true,locationAllowed:true,confirmedPlaces:2,confirmedLocalities:[municipal,original],facts:ready}
   const calls:string[]=[]
   const result=await runInterview(input,async r=>envelope(checkedDecision(r.generationConfig.responseJsonSchema,{
     intent:'REQUEST',status:'READY',reply:{action:'SEARCH',next:'READY',changedStops:[1,2],
      stops:[{city:original,lookup:{phrase:'Probne škole'}},{city:'Novi Sad',lookup:{phrase:'Probnog trga'}}]}
   })),undefined,async q=>{
     calls.push(q)
     return calls.length===1?{city:original,placeId:'gn:792680',latitude:44.8,longitude:20.46,area:null,resolutionId:'new-start',privateLabel:'Probna škola'}
       :{city:'Novi Sad',area:null,placeId:'gn:3194360',latitude:45.24,longitude:19.84,resolutionId:'new-end',privateLabel:'Probni trg'}
   },undefined,undefined,async()=>assert.fail('unexpected extra question'))
   assert.equal(calls.length,2)
   assert.deepEqual(result.facts.locationChange?.stops,[1,2])
   assert.equal(result.mapAck,true)
   assert.deepEqual(result.facts.mapRequest?.suggestions?.map(h=>typeof h==='object' && h?.resolutionId),['new-start','new-end'])
})
