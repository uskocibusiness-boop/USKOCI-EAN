import assert from 'node:assert/strict'
import test from 'node:test'
import type { Language } from '../../supabase/functions/_shared/region/markets.ts'
import { base, contextOf, envelope, task } from './dialogue.mts'
import { runInterview, type InterviewFacts } from '../../supabase/functions/_shared/interview/index.ts'
import { markets, type MarketCode } from '../../supabase/functions/_shared/region/markets.ts'

const corrections: Record<Language,[string,string,string]> = {
 'sr-Latn':['Pomoć pri nošenju dva ormara u Nišu sutra, dve osobe, 5000 RSD ukupno.','Ne 5000 nego 6200.','Umesto dve osobe, ipak tri.'],
 'sr-Cyrl':['Помоћ при ношењу два ормара у Нишу сутра, две особе, 5000 РСД укупно.','Не 5000 него 6200.','Уместо две особе, ипак три.'],
 bs:['Pomoć pri nošenju dva ormara u Sarajevu sutra, dvije osobe, 150 KM ukupno.','Umjesto 150 KM, 180 KM ukupno.','Umjesto dvije osobe, ipak tri.'],
 hr:['Pomoć pri nošenju dva ormara u Zagrebu sutra, dvije osobe, 100 EUR ukupno.','120 umjesto 100.','Umjesto dvije osobe trebaju tri.'],
 sl:['Čiščenje stanovanja v Ljubljani jutri, dve osebi, 100 EUR skupaj.','120 namesto 100.','Tri osebe namesto dveh.'],
 mk:['Чистење на стан во Скопје утре, две лица, 5000 денари вкупно.','6200 наместо 5000.','Три лица наместо две.'],
 sq:['Pastrim banese në Tiranë nesër, dy persona, 5000 ALL gjithsej.','6200 në vend të 5000.','Tre persona në vend të dy.'],
 en:['Moving help with two wardrobes in Belgrade tomorrow, two workers, 5000 RSD total.','6200 instead of 5000.','Three workers instead of two.'],
}

const locales: Record<Language,MarketCode>={'sr-Latn':'RS','sr-Cyrl':'RS',bs:'BA',hr:'HR',sl:'SI',mk:'MK',sq:'AL',en:'RS'}

for(const language of Object.keys(corrections) as Language[]){
  test(language+' three model edits preserve language, current amount, crew, schedule and separate fields',async()=>{
    let facts: InterviewFacts | undefined
    const market=locales[language]
    const {currency,timeZone}=markets[market]
    const amount=language==='bs'?180:language==='hr'||language==='sl'?120:6200
    const initial=language==='bs'?150:language==='hr'||language==='sl'?100:5000
    const prices=[initial,amount,amount]
    for(const [i,text] of corrections[language].entries()){
      const patch=i===0?{...task,people:2,payment:{...task.payment,currency,minor:initial*100}}:
        i===1?{payment:{...task.payment,currency,minor:amount*100}}:{people:3}
      const result = await runInterview({...base,market,language,currency,timeZone,text,facts},async request=>{
        const context=contextOf(request)
        assert.equal(context.language,language)
        assert.equal(context.text,text)
        assert.equal(context.currency,currency)
        if(i) assert.equal(context.known.payment.minor,prices[i-1]!*100)
        return envelope({status:'READY',intent:'REQUEST',reply:language==='sr-Cyrl'?'Проверите измену.':'Proverite izmenu.',...patch})
      })
      facts=result.facts
      assert.equal(facts.price?.minor,prices[i]!*100)
      assert.equal(facts.price?.currency,currency)
      assert.equal(facts.people,i===2?3:2)
      assert.equal(facts.schedule?.kind,'FLEXIBLE')
      assert.equal(facts.priceBasis,'TOTAL')
    }
  })
}
