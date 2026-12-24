import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { indexCatalog } from '../../supabase/functions/_shared/interview/catalog.ts'
import { validLabel, key } from '../../supabase/functions/_shared/interview/text.ts'
import { base,envelope,ref } from './dialogue.mts'
import { checkedDecision } from './schema.mts'

test('catalogue keeps display accents, canonicalizes equivalent spellings and aliases',()=>{
  for (const [label,plain] of [
    ['Časovi bulerías','Casovi bulerias'],['Obuka za Würth','Obuka za Wurth'],
    ['Kurs café crème','Kurs cafe creme'],['Montaža Hörmann','Montaza Hormann'],
    ['Šivenje São Paulo','Sivenje Sao Paulo'],['Snimanje español','Snimanje espanol'],
    ['Kurs šminkanja Lancôme','Kurs sminkanja Lancome'],['Crêpes','Crepes'],
    ['Kurs češtiny','Kurs cestiny'],['Düğün','Dugun'],
  ] as const) {
    for(const spelling of [label,label.normalize('NFD'),label.toUpperCase()]){
      assert.ok(validLabel(spelling),spelling)
      assert.equal(key(spelling),key(plain))
    }
  }
  for(const label of ['Obuka za C#','Obuka za C++','Obuka za .NET','Kurs ß','Tromsø','Lørem','Kurs Łódź',
    'O\u0301\u0301buka','O\u200bbuka','O\u0301buka 123456','O\u0301buka https://test.invalid'])
    assert.equal(validLabel(label),false,label)
  const index=indexCatalog(base.catalog!)
  assert.equal(index.names.get(key('Guítar léssons'))?.id,index.names.get(key('Časovi gitare'))?.id)
})

test('both interview roles can propose the same accented catalogue entry in one turn',async ()=>{
  const label='Časovi bulerías'
  for (const role of ['NEED','WORKER'] as const) {
    const work=role==='WORKER'
    let count=0
    const result=await runInterview({...base,role,text:work?'Privatno podučavam bulerías na gitari.':'Treba mi čas bulerías na gitari.'},async req=>{
      count++
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
        intent:work?'OFFER':'REQUEST',status:'ASK',missing:['places'],reply:'Gde bi bili časovi?',
        services:[{ref:ref('Časovi gitare'),newLevels:[label],modes:['ON_SITE'],...(work?{capacity:'PRIVATE'}:{})}],
      }))
    })
    assert.equal(count,1)
    assert.equal(result.facts.services[0]!.label,label)
    assert.equal(result.facts.services[0]!.parentId,indexCatalog(base.catalog!).names.get('casovi gitare')!.id)
  }
})
