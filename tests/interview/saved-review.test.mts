import test from 'node:test'
import assert from 'node:assert/strict'
import {draftSummary,reviewStep,reviewFieldLabel} from '../../src/interview/draft-summary.ts'
import {catalog} from '../../src/i18n/catalog.ts'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {base,envelope,ref} from './dialogue.mts'
import {assertSchema} from './schema.mts'
import {fixture} from './session-fixture.mts'

const user='Dva nastavnika engleskog na daljinu, bilo kada. Tražim ponude.'
const offer={services:[{ref:ref('Časovi engleskog jezika'),newLevels:[],modes:['REMOTE']}],
  people:2,time:{kind:'FLEXIBLE'},payment:{mode:'OFFERS'},title:'Časovi engleskog',
  description:['Časovi engleskog jezika preko interneta.']}
const complete=(task:unknown,reply:string)=>({intent:'REQUEST',status:'READY',task,reply})

for (const people of [undefined,4,1,2,'price-only'] as const) {
  test('the saved card follows the structured edit even when the reply says four, people='+people,async()=>{
    const app=fixture()
    const original=await runInterview({...base,text:user},async()=>envelope(complete(offer,'Pogledajte zadatak.')))
    const draft=app.record({draftId:'first',requestId:'original',role:'NEED',text:user,version:0})
    Object.assign(draft,{facts:original.facts,stage:'READY'})
    const priceOnly=people==='price-only'
    const text=priceOnly?'Četiri osobe, ukupno 4800 dinara.':people===1?'Потребна је само једна особа.':'Promenite broj ljudi na četiri.'
    const reply='Sada su upisane četiri osobe. Pogledajte zadatak.'
    let calls=0
    app.io.send=async packet=>{
      const result=await runInterview({...base,text:packet.text,facts:draft.facts},async req=>{
        calls++
        const answer=complete(priceOnly?[{payment:{mode:'MY_PRICE',currency:'RSD',minor:480000,basis:'TOTAL'}}]:
          people==null?null:[{people}],reply)
        assertSchema(req.generationConfig.responseJsonSchema,answer)
        return envelope(answer)
      })
      const saved=app.success(packet)
      const final=saved.draft!
      Object.assign(final,{facts:result.facts,stage:result.status})
      final.turns.at(-1)!.reply=result.reply
      return saved
    }
    const page=await app.open('NEED',draft.id)
    assert.equal(!!page.snapshot().unchangedDraft,false)
    await page.send(text)
    const after=page.snapshot().draft!
    const expected=priceOnly ? 2 : people??2
    assert.equal(calls,1)
    assert.equal(reviewStep(after),'ready')
    assert.equal(after.turns.at(-1)?.reply,reply)
    assert.equal(after.facts.people,expected)
    const rows=draftSummary(after,'sr-Latn',key=>key).facts
    assert.equal(rows.find(row=>row.art==='people')?.label,'Broj izvršilaca')
    assert.equal(rows.find(row=>row.art==='people')?.text,expected===1?'1 osoba':expected+' osobe')
    assert.equal(!!page.snapshot().unchangedDraft,!priceOnly && expected===2)
    const changed=page.snapshot().changedFields
    assert.deepEqual(changed,priceOnly?['Cena']:expected===2?undefined:['Broj osoba'])
    assert.deepEqual(changed?.map(field=>reviewFieldLabel(field,key=>catalog[key]?.['sr-Cyrl']??key)),
      priceOnly?['Цена']:expected===2?undefined:['Број извршилаца'])
    if (priceOnly) {
      assert.equal(after.facts.price?.minor,480000)
      assert.match(rows.find(row=>row.art==='money')!.text,/4[.\s]?800\s*RSD/u)
    }
    const cyrl=draftSummary(after,'sr-Cyrl',key=>catalog[key]?.['sr-Cyrl']??key)
    assert.equal(cyrl.facts.find(row=>row.art==='people')?.label,'Број извршилаца')
    assert.match(cyrl.facts.find(row=>row.art==='people')?.text??'',/^\d особ[ае]$/u)
    page.close()
    const history=await app.open('NEED',draft.id)
    assert.equal(history.snapshot().draft?.facts.people,expected)
    assert.equal(!!history.snapshot().unchangedDraft,false)
    assert.equal(history.snapshot().changedFields,undefined)
    history.close()
  })
}

test('only consecutive confirmed reviews may label a draft unchanged, including a repeated request for review',async()=>{
  for (const change of ['none','version','proposal','price','photo','role','time','title','pin','bio','newer','pair','many','other','same-instant','ambiguous','location']) {
    const app=fixture()
    const work=change==='role' || change==='bio'
    const role=work?'WORKER':'NEED'
    const draft=app.record({draftId:'one',requestId:'earlier',role,text:'Prva poruka',version:0})
    draft.stage=change==='proposal'?'ASK':'READY'
    draft.facts=work?{services:[{id:'s',label:'Prevod',capacity:'PRIVATE',modes:['REMOTE']}],bio:'Prevodim.'}:
      {services:[{id:'s',label:'Prevod',modes:['REMOTE']}],people:2,schedule:{kind:'FLEXIBLE'},priceMode:'OFFERS',
        title:'Prevod',description:'Prevod teksta.'}
    if(change==='same-instant') draft.facts.schedule={kind:'FIXED_WINDOW',startsAt:'2027-05-01T20:00:00+02:00'}
    app.io.send=async packet=>{
      const saved=app.success(packet)
      const next=saved.draft!
      next.stage='READY'
      next.facts=structuredClone(draft.facts)
      if (change==='version') next.version++
      if (['pair','many','ambiguous','location'].includes(change)) next.facts.people=4
      if (change==='many') next.facts.durationMinutes=120
      if (change==='other' || change==='ambiguous') next.facts.services[0]!.id='other'
      if (change==='location') next.facts.locations=['Novi Sad']
      if (['price','pair','many'].includes(change)) Object.assign(next.facts,{priceMode:'MY_PRICE',price:{currency:'RSD',minor:480000},priceBasis:'TOTAL'})
      if (change==='time' || change==='same-instant') next.facts.schedule={kind:'FIXED_WINDOW',startsAt:'2027-05-01T18:00:00Z'}
      if (change==='title') next.facts.title='Novi naslov'
      if (change==='bio') next.facts.bio='Prevodim knjige.'
      if (change==='photo') next.mediaIds=['other']
      if (change==='pin') next.points=[{placeId:'other',latitude:44,longitude:20,confirmed:true}]
      if (change==='newer') next.turns.push({...next.turns.at(-1)!,requestId:'more'})
      return saved
    }
    const page=await app.open(role,draft.id)
    await page.send('Može još jednom pregled?')
    assert.equal(!!page.snapshot().unchangedDraft,change==='none' || change==='role',change)
    const labels:Record<string,string[]>={price:['Cena'],time:['Termin'],title:['Naslov'],pair:['Cena','Broj osoba']}
    assert.deepEqual(page.snapshot().changedFields,labels[change],change)
    assert.deepEqual([app.sent.length,app.commits.length],[1,0])
    page.close()
  }
})
