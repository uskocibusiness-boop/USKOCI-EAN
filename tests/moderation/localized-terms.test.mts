import test from 'node:test'
import assert from 'node:assert/strict'
import { moderatePublic, type PublicInput } from '../../supabase/functions/_shared/moderation/index.ts'
import { markets, type MarketCode, type Language } from '../../supabase/functions/_shared/region/markets.ts'

const examples: Record<Language,[string,string,string,string,string,string]> = {
 'sr-Latn':['Dva ormara.','Tri ormara.','Ukupno 6000.','Po dve hiljade.', 'Ne mora kombi.', 'Ponesite svoj alat.'],
 'sr-Cyrl':['Два ормара.','Три ормара.','Укупно 6000.','По две хиљаде.','Не мора комби.', 'Понесите свој алат.'],
 bs:['Dva ormara.','Tri ormara.','Ukupno 6000 KM.','Dvije tisuće po osobi.','Ne mora kombi.', 'Ponesite svoj alat.'],
 hr:['Dva ormara.','Tri ormara.','Ukupno 6000.','Dvije tisuće po osobi.', 'Ne mora kombi.', 'Ponesite svoj alat.'],
 sl:['Dve omari.','Tri omare.','Skupaj 6000.','Dva tisoč na osebo.', 'Kombi ni potreben.', 'Prinesite svoje orodje.'],
 mk:['Два ормари.','Три ормари.','Вкупно 6000.','Две илјади по лице.', 'Не мора комби.', 'Мора да имате алат.'],
 sq:['Dy dollapë.','Tre dollapë.','Gjithsej 6000.','Dy mijë për person.', 'Nuk ju duhet furgon.', 'Duhet të keni veglat.'],
 en:['Two wardrobes.','Three wardrobes.','Total 6000.','Two thousand per person.', 'No need for a van.', 'Bring your own tools.'],
}
const marketFor: Record<Language,MarketCode> = {
  'sr-Latn':'RS','sr-Cyrl':'RS',bs:'BA',hr:'HR',sl:'SI',mk:'MK',sq:'AL',en:'RS',
}

function task(language:Language): PublicInput {
  const market = marketFor[language]
  const currency = markets[market].currency
  return {kind:'ANSWER',market,language,currency,now:'2026-12-20T08:30:00.000Z',text:'',
    terms:{title:'Pomoć pri nošenju stvari',description:'dva ormara, 80 kg, tri kutije.',people:2,
      mode:'ON_SITE',priceMode:'MY_PRICE',price:{currency,minor:500000},priceBasis:'TOTAL',schedule:{kind:'FLEXIBLE'}}}
}

test('the eight launch languages compare quantity, total, per-person pay and equipment locally', async () => {
  let calls = 0
  for (const language of Object.keys(examples) as Language[]) {
    const original = task(language)
    for (const [i,text] of examples[language].entries()) {
      const outcome = await moderatePublic({...original,text},async()=>{calls++; throw Error('disabled')})
      const allowed = i===0 || i===4
      assert.equal(outcome.decision,allowed ? 'ALLOW':'BLOCK',text)
      assert.equal(outcome.reason,allowed ? 'OK':'TERMS_CHANGE',text)
      assert.equal(outcome.source,'LOCAL')
    }
  }
  assert.equal(calls,0)
})

test('a short or spoken reply cannot confirm a different quantity, weight, rate or required equipment', async () => {
  const original = task('sr-Latn')
  for (const [text,question] of [
    ['Tri ormara.'],['Četiri kutije.'],['Tri ormara i dva ormara.'],['Težina je 95 kilograma.'],
    ['Četiri.','Koliko kutija ima?'],['Da.','Tri ormara?'],['Tako je.','Četiri kutije?'],
    ['Važi.','Po 2000 svakome?'],['Po 2000 svakome.'],['Ukupno šest hiljada.'],
    ['Da.','Donesem li alat?'],['Treba da imate kombi.'],['Potrebno je da donesete alat.'],
    ['Ne mora kombi, ali morate doneti svoj alat.'],['Ipak više nema lifta.'],
  ] as const) {
    const outcome = await moderatePublic({...original,text,question})
    assert.equal(outcome.decision,'BLOCK',text+' '+(question??''))
    assert.equal(outcome.reason,'TERMS_CHANGE')
  }
  assert.equal((await moderatePublic({...original,text:'Dvadeset kutija.'})).decision,'REVIEW')
  assert.equal((await moderatePublic({...original,text:'Dve palete.'})).decision,'REVIEW')
})

test('repeating a bound or price and clarifying who supplies equipment remain ordinary answers', async () => {
  const original = task('sr-Latn')
  for (const [text,question] of [
    ['Dva ormara i ukupno tri kutije.'],['Da.','Tri kutije?'],['Tri.','Koliko kutija?'],
    ['Do 80 kilograma.'],['80 kg.'],['Ima lift.'],['Ne.','Da li moramo doneti alat?'],['Alat donosim ja.'],
    ['Ukupno pet hiljada.'],['Da.','Ukupno 5000?'],['Da, 5000 dinara ukupno.','Je li 5000 dinara ukupno?'],
  ] as const) {
    const outcome = await moderatePublic({...original,text,question})
    assert.equal(outcome.decision,'ALLOW',text+' '+(question??''))
  }
  const bosnian = task('bs')
  assert.equal((await moderatePublic({...bosnian,text:'Ukupno 5000 KM.'})).decision,'ALLOW')
  assert.equal((await moderatePublic({...bosnian,text:'Ukupno 5000 KM.',
    terms:{...bosnian.terms,priceBasis:'PER_PERSON'}})).decision,'BLOCK')
})
