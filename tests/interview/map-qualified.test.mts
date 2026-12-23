import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { processGeo } from '../../supabase/functions/_shared/places/geo.ts'
import { base, task, envelope } from './dialogue.mts'

test('a registered settlement is retained in SEARCH, never pass an arbitrary neighborhood, wrong town or entrance',async()=>{
  for (const [city,neighborhood,expected] of [
    ['Novi Sad','Bukovac','Bukovac, Novi Sad'],
    ['Bukovac, Novi Sad',undefined,'Bukovac, Novi Sad'],
    ['Нови Сад','Буковац','Буковац, Нови Сад'],
    ['Novi Sad','Tajni ulaz 2','Novi Sad'],
    ['Novi Sad','Detelinara','Novi Sad'],
    ['Kikinda','Bukovac','Kikinda'],
  ] as const) {
    let calls=0
    const result=await runInterview({...base,requestId:'a',mapAck:true,locationAllowed:true,
      text:'Ogledna 9 u Bukovcu kod Novog Sada.'},async()=>envelope({
      intent:'REQUEST',status:'ASK',task:{services:task.services},
      reply:{action:'SEARCH',next:'time',stops:[{city,...(neighborhood && {neighborhood}),lookup:{phrase:'Ogledna 9'}}]},
    }),undefined,async query=>{
      calls++
      assert.equal(query,'Ogledna 9, '+expected)
      const hit=await processGeo({mode:'SEARCH',inline:true,confirm:true,text:query},async(step,args)=>{
        if(step==='BEGIN') return {market:'RS',language:'sr-Latn'}
        assert.equal(args.territoryId,'rs:n:802760')
        return {resolutionId:'00000000-0000-4000-8000-000000000001',placeId:'gn:3194360'}
      },{enabled:'enabled',token:'fixture',transport:async()=>Response.json([{lat:45.25,lon:19.84,
        display_name:'Ogledna 9, Bukovac',address:{country_code:'rs',village:'Bukovac',
          municipality:'Novi Sad',road:'Ogledna',house_number:'9'}}])})
      if (!('candidates' in hit) || !hit.verified) return 'missing'
      const {label:_,...proof}=hit.verified
      return proof
    },undefined,undefined,async()=> 'Možete li da precizirate mesto?')
    assert.equal(calls,1)
    assert.deepEqual(result.facts.mapRequest?.queries,['Ogledna 9, '+expected])
    assert.equal(result.mapAck,expected.includes(',')?true:undefined)
  }
})

test('editing stop two retains an unchanged qualified first stop, never another town or a moved pin',async()=>{
  const point={latitude:45.25,longitude:19.84,placeId:'gn:3194360',resolutionId:'p',city:'Novi Sad',area:null}
  const input={...base,requestId:'a',text:'Iz Ogledne 9 u Bukovcu kod Novog Sada do Druge 17, Novi Sad.',
    locationAllowed:true,mapAck:true}
  const answer=(stops:unknown[],changes?:number[])=>envelope({intent:'REQUEST',status:'ASK',
    task:{services:task.services},reply:{action:'SEARCH',next:'time',stops},changedStops:changes})
  const source=await runInterview(input,async()=>answer([
    {city:'Novi Sad',neighborhood:'Bukovac',lookup:{phrase:'Ogledna 9'}},
    {city:'Novi Sad',lookup:{phrase:'Druga 17'}},
  ]),undefined,async q=>q.includes('Ogledna')?{...point,city:'Bukovac'}:point)
  const {mapNext,mapRequest,...facts}=source.facts
  assert.ok(mapNext && mapRequest && source.mapAck)
  for (const [confirmed,first,retained] of [
    ['Bukovac',{city:'Bukovac'},true],
    ['Bukovac',{city:'Novi Sad',neighborhood:'Bukovac'},true],
    ['Bukovac',{city:'Bukovac, Novi Sad'},true],
    ['Bukovac',{city:'Буковац (Нови Сад)'},true],
    ['Bukovac',{city:'Bukovac, Despotovac'},false],
    ['Futog',{city:'Bukovac, Novi Sad'},false],
  ] as const) {
    const queries:string[]=[]
    const result=await runInterview({...input,requestId:'b',text:'Na odredištu je zapravo Druga 44.',
      confirmedPlaces:2,confirmedLocalities:[confirmed,'Novi Sad'],facts},
      async()=>answer([first,{city:'Novi Sad',lookup:{phrase:'Druga 44'}}],[2]),undefined,
      async query=>{queries.push(query);return point},undefined,undefined,async()=> 'Možete li da precizirate mesto?')
    assert.deepEqual(queries,['Druga 44, Novi Sad'])
    assert.deepEqual(result.facts.locationChange?.stops,retained?[2]:[2,1])
    assert.equal(result.missing.includes('address'),!retained)
    if (retained) assert.equal(result.facts.locations?.[0],'Bukovac, Novi Sad')
  }
})
