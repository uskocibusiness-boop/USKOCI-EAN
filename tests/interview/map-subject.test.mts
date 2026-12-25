import assert from 'node:assert/strict'
import test from 'node:test'
import { lookupResult } from '../../supabase/functions/_shared/interview/map-search.ts'
import { processGeo } from '../../supabase/functions/_shared/places/geo.ts'

const candidate=(label:string,latitude:number)=>({label,latitude,longitude:20.4})

test('ambiguous previews require the requested subject, not just a matching city',()=>{
  for (const [city,provider] of [['Niš','Ниш'],['Београд','Beograd'],['Kragujevac','Крагујевац']] as const) {
    const query='Plavi krug, '+city
    const a=candidate('Плави круг исток, '+provider,44.1)
    const b=candidate('Плави круг запад, '+provider,44.2)
    const other=candidate('Druga radnja, '+city,44.3)
    for (const candidates of [[a,other],[other,candidate('Vrtić, '+provider,44.4)]])
      assert.equal(lookupResult(query,{candidates}),'several')
    assert.deepEqual(lookupResult(query,{candidates:[a,b]}),{status:'several',previews:[a,b]})
    assert.equal(lookupResult(query,{candidates:[a,{...b,latitude:a.latitude}]}),'several')
    const numbers=[candidate('17, Огледна, Исток, '+provider,44.1),candidate('Огледна 17, Запад, '+provider,44.2)]
    assert.deepEqual(lookupResult('Ogledna 17, '+city,{candidates:numbers}),{status:'several',previews:numbers})
    assert.equal(lookupResult('Ogledna 7, '+city,{candidates:numbers}),'several')
  }
})

test('a provider cannot discard a qualifier from an explicitly requested landmark',async()=>{
  for (const [query,name,ok] of [
    ['Plavi krug','Круг',false],['Плави круг','Plavi',false],['Plavi krug zapad','Plavi krug',false],
    ['Plavi krug','Плави круг',true],['TC Plavi krug','Плави круг',true],['SPC','СПЦ Дворана',true],
  ] as const) {
    const steps:string[]=[]
    const result=await processGeo({mode:'SEARCH',inline:true,confirm:true,text:query+', Niš'},async step=>{
      steps.push(step)
      return step==='BEGIN'?{market:'RS',language:'sr-Latn'}:
        {resolutionId:'00000000-0000-4000-8000-000000000001',placeId:'gn:787657'}
    },{enabled:'enabled',token:'local-only',transport:async()=>Response.json([{
      display_name:name+', Ниш',lat:43.32,lon:21.91,class:'amenity',
      address:{country_code:'rs',city:'Ниш',amenity:name},
    }])})
    assert.ok('candidates' in result)
    assert.equal(!!result.verified,ok,query+' / '+name)
    assert.deepEqual(steps,ok?['BEGIN','RESOLVE']:['BEGIN'])
  }
})
