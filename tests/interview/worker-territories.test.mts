import assert from 'node:assert/strict'
import test from 'node:test'
import { territoryName } from '../../src/places/territories.ts'
import { availableModes, catalogRef, indexCatalog } from '../../supabase/functions/_shared/interview/catalog.ts'
import { bindCoverage, coverageIssues } from '../../supabase/functions/_shared/interview/coverage.ts'
import { cleanPlace } from '../../supabase/functions/_shared/interview/services.ts'
import { mergeWorkerServices } from '../../supabase/functions/_shared/interview/worker-changes.ts'
import { allTerritories, territoryContains } from '../../supabase/functions/_shared/places/territories.ts'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { base, contextOf, envelope, job, ref, respond } from './dialogue.mts'
import { seedCatalog } from './seed.mts'

const index = indexCatalog(seedCatalog)
const rs = { market:'RS' }
const worker = { role:'WORKER' } as const
const ns = 'gn:3194360'
const bg = 'gn:792680'
const voj = 'gn:784272'
const serbia = 'country:RS'
const english = ref('Časovi engleskog jezika')
const tutor = (modes:string[]) => ({ref:english,modes,capacity:'PRIVATE'})

test('each RS label in both scripts survives the worker place validator and preserves its registry ID',()=>{
  const territories = allTerritories().filter(t => t.market === 'RS')
  for (const unit of territories) {
    for (const language of ['sr-Latn','sr-Cyrl'] as const) {
      const label = cleanPlace(territoryName(unit,language))
      const result = bindCoverage('RS',[label])
      assert.deepEqual(result,{areas:[unit.name],territoryIds:[unit.id]},label)
      assert.deepEqual(coverageIssues(rs,{services:[],...result}),[],label)
    }
  }
})

test('registered forms, administrative qualifiers and city labels select the intended unit only',()=>{
  for (const [id,labels] of [
    [ns,['Novi Sad','Новом Саду','Novi Sad, Srbija','Novi Sad (Vojvodina)','Нови Сад, Војводина, Србија']],
    [bg,['Grad Beograd','Београду','Beograd, Srbija','Belgrade (Serbia)']],
    [voj,['AP Vojvodina','Аутономна покрајина Војводина','Vojvodini','Cela Vojvodina','Vojvodina (Srbija)']],
    [serbia,['Србији','Republika Srbija','Cela Srbija','Читава Србија','Cela teritorija Srbije']],
    ['gn:787657',['Grad Niš','Nisu','Нишу']],
    ['gn:784252',['Vračar (Beograd)','Врачару']],
    ['rs:n:802883',['Futog (Novi Sad)','Футогу']],
    ['rs:n:802760',['Bukovac (opština Novi Sad)','Буковац, Нови Сад']],
    ['gn:3189595',['Subotica (Vojvodina)']],
    ['rs:n:738689',['Subotica (Svilajnac)']],
  ] as const) {
    for (const label of labels) assert.deepEqual(bindCoverage('RS',[label]).territoryIds,[id],label)
  }
  assert.deepEqual(bindCoverage('RS',['Novom Sadu','Београд, Србија'],15),
    {areas:['Novi Sad','Beograd'],radiusKm:15})
  assert.deepEqual(bindCoverage('RS',['Novi Sad','Futog']).territoryIds,[ns,'rs:n:802883'])
  assert.deepEqual(bindCoverage('RS',['Grad Novi Sad','Futog']).territoryIds,['rs:o:89010'])
  assert.deepEqual(bindCoverage('RS',['Novi Sad, Srbija','Kikinda','AP Vojvodina','Београд','Нишу']).territoryIds,
    [voj,bg,'gn:787657'])
  assert.deepEqual(bindCoverage('RS',['Beograd','Vojvodina','Cela Srbija']).territoryIds,[serbia])
  assert.equal(territoryContains(voj,ns),true)
  assert.equal(territoryContains(voj,bg),false)
  assert.equal(territoryContains(bg,'gn:784252'),true)
  assert.equal(territoryContains(serbia,bg),true)
  assert.equal(territoryContains(serbia,'country:HR'),false)
})

test('reject ambiguous, inconsistent or foreign qualifiers, street fragments and free text as a whole',()=>{
  for (const label of ['Bukovac','Bukovac, Srbija','Subotica (Srbija)','Bukovac (Novi Sad?)',
    'Novi Sad, Beograd','Beograd (Vojvodina)','Novi Sad, Hrvatska','Beograd, Novi Sad, Srbija',
    'Srbija, Novi Sad','Indija','Novi Sad 5','Radim u Novom Sadu','Beograd i Novi Sad','Србија и Хрватска']) {
    assert.throws(()=>bindCoverage('RS',['Vojvodina',label]),/INVALID_COVERAGE/,label)
  }
  for (const label of ['Cela Srbija','AP Vojvodina','Grad Novi Sad'])
    assert.throws(()=>bindCoverage('RS',[label],20),/INVALID_COVERAGE/,label)
})

test('one shared on-site territory for English in both modes, painting and freight, then remote-only',async()=>{
  const start = await respond({...job,services:[tutor(['ON_SITE','REMOTE']),
    {ref:ref('Molerski radovi'),modes:['ON_SITE'],capacity:'PRIVATE'},
    {ref:ref('Prevoz robe'),modes:['ON_SITE'],capacity:'PRIVATE'}],
    places:['Нови Сад, Србија','Beogradu'],bio:'Držim časove engleskog. Bavim se i molerajem i prevozom robe.'},
    {...worker,text:'Držim časove engleskog uživo i na daljinu. Krečim i prevozim robu u Novom Sadu i Beogradu kao fizičko lice.'})
  assert.equal(start.status,'READY')
  assert.deepEqual(start.facts.areas,['Novi Sad','Beograd'])
  assert.deepEqual(start.facts.territoryIds,[ns,bg])
  assert.equal(start.facts.radiusKm,undefined)
  const edit = await respond({status:'READY',places:['АП Војводина','Београд']},
    {...worker,facts:start.facts,language:'sr-Cyrl',text:'Ипак у целој Војводини и Београду.'})
  assert.deepEqual(edit.facts.territoryIds,[voj,bg])
  assert.deepEqual(edit.facts.services,start.facts.services)
  const remote = await respond({status:'READY',removeIndices:[1,2],services:[{...tutor(['REMOTE']),replaceIndex:0}],
    clear:['places','bio']},{...worker,facts:edit.facts,text:'Samo engleski na daljinu. Uklonite opis i ostalo.'})
  assert.equal(remote.status,'READY')
  assert.deepEqual(remote.facts.services.map(r=>r.modes),[['REMOTE']])
  assert.equal(remote.facts.territoryIds,undefined)
  assert.equal(remote.facts.areas,undefined)
})

test('a partial capacity answer cannot drop the area, while an explicit move to remote work can',async()=>{
  const modes = ['ON_SITE','REMOTE']
  const start = await respond({status:'ASK',services:[{ref:english,modes}],places:['Novi Sad, Srbija','Beograd'],
    missing:['capacity']},{...worker,text:'Držim časove engleskog uživo u Novom Sadu i Beogradu i na daljinu.'})
  const complete = await respond({status:'READY',services:[tutor(modes)],places:[]},
    {...worker,text:'Kao fizičko lice.',facts:start.facts})
  assert.equal(complete.status,'READY')
  assert.deepEqual(complete.facts.territoryIds,[ns,bg])
  const radius = await respond({status:'READY',places:['Нови Сад'],radiusKm:25},
    {...worker,text:'Uživo samo do 25 km od Novog Sada.',facts:complete.facts})
  assert.equal(radius.facts.radiusKm,25)
  assert.equal(radius.facts.territoryIds,undefined)
  const region = await respond({status:'READY',clear:['radiusKm'],places:['AP Vojvodina']},
    {...worker,text:'Umesto tog kruga biram celu Vojvodinu.',facts:radius.facts})
  assert.equal(region.facts.radiusKm,undefined)
  assert.deepEqual(region.facts.territoryIds,[voj])
  const remote = await respond({status:'READY',services:[{...tutor(['REMOTE']),replaceIndex:0}],places:[]},
    {...worker,text:'Ipak samo onlajn.',facts:region.facts})
  assert.equal(remote.status,'READY')
  assert.equal(remote.facts.territoryIds,undefined)
  assert.equal(remote.facts.areas,undefined)
  assert.equal(remote.facts.radiusKm,undefined)
})

test('expanding a row into both modes keeps each identical service-mode only once',async()=>{
  const split = [tutor(['REMOTE']),tutor(['ON_SITE'])]
  const start = await respond({...job,services:split,bio:'Držim časove engleskog jezika.'},
    {...worker,text:'Držim časove engleskog jezika u Vojvodini i na daljinu kao fizičko lice.'})
  for (const replaceIndex of [0,1]) {
    const edit = await respond({status:'READY',services:[{...tutor(['ON_SITE','REMOTE']),replaceIndex}]},
      {...worker,facts:start.facts,text:'Potvrđujem oba načina.'})
    assert.equal(edit.status,'READY')
    assert.deepEqual(edit.facts.services.flatMap(s=>s.modes).sort(),['ON_SITE','REMOTE'])
    assert.deepEqual(edit.facts.territoryIds,[voj])
    assert.ok(edit.facts.services.every(s=>s.capacity==='PRIVATE'))
  }
  const input = {...base,...worker,facts:start.facts,businessEnabled:true}
  assert.throws(()=>mergeWorkerServices(index,input,
    [{...tutor(['ON_SITE','REMOTE']),replaceIndex:1,capacity:'BUSINESS'}],undefined),/INVALID_MODEL_RESPONSE/)
  assert.equal(start.facts.services.length,2)
})

test('an overlapping remote workshop mode must not lose or replace the prior handoff',()=>{
  const ref = catalogRef(index.rows.find(r=>r.exchange)!)
  assert.ok(ref)
  const input = {...base,...worker}
  const remote = {ref,modes:['REMOTE'],capacity:'PRIVATE',exchangeCity:'Novi Sad'}
  const onsite = {ref,modes:['ON_SITE'],capacity:'PRIVATE'}
  const services = mergeWorkerServices(index,input,[remote,onsite],undefined)
  const before = {...input,facts:{services}}
  const both = {...remote,modes:['REMOTE','ON_SITE'],replaceIndex:1}
  assert.deepEqual(mergeWorkerServices(index,before,[both],undefined),services)
  assert.throws(()=>mergeWorkerServices(index,before,[{...both,exchangeCity:'Beograd'}],undefined),
    /INVALID_MODEL_RESPONSE/)
})

test('all dual-mode catalogue services can offer both with a named territory and required handoff',async()=>{
  const dual = index.rows.filter(n=>n.kind==='SERVICE' && availableModes(index,n).length===2)
  assert.ok(dual.length>0)
  for (const node of dual) {
    const row = {ref:catalogRef(node),modes:['REMOTE','ON_SITE'],capacity:'PRIVATE',
      ...(node.exchange ? {ship:true} : {})}
    const result = await respond({...job,services:[row],places:['Република Србија']},
      {...worker,text:'Nudim ovu uslugu uživo širom Srbije i na daljinu, kao fizičko lice.'})
    assert.equal(result.status,'READY',node.label)
    assert.deepEqual(result.facts.territoryIds,[serbia],node.label)
    assert.deepEqual(result.facts.services[0]?.modes,row.modes,node.label)
  }
})

test('real homonyms reach Gemini as registry choices while another city survives the question',async()=>{
  const input={...base, ...worker,text:'Engleski predajem u Vršcu i Beloj Crkvi.'}
  const initial={...job,places:['Vršac','Bela Crkva'],services:[tutor(['ON_SITE'])],bio:''}
  const next='Da li mislite na Belu Crkvu u Banatu ili onu kod Krupnja?'
  let calls=0
  const accepted=await runInterview(input,async()=>envelope(initial),undefined,undefined,()=>async req=>{
    calls++
    const feedback=contextOf(req).correction
    assert.equal(feedback.issue,'INVALID_COVERAGE')
    const names=feedback.areaChoices.map((path:string[])=>path[0]).sort()
    assert.deepEqual(names,['Bela Crkva (Krupanj)','Bela Crkva (naselje)'])
    assert.doesNotMatch(JSON.stringify(feedback),/Engleski|predajem|Vršac|prethodni|\d{4}/u)
    return envelope({...initial,status:'ASK',places:['Vršac'],missing:['places'],reply:next})
  })
  assert.equal(calls,1)
  assert.equal(accepted.status,'ASK')
  assert.equal(accepted.reply,next)
  assert.deepEqual(accepted.facts.areas,['Vršac'])
  assert.deepEqual(bindCoverage('RS',['Vršac','Bela Crkva (Vojvodina)']).territoryIds,['gn:784136','rs:n:800767'])
})
