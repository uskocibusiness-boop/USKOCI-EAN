import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope,treeOf} from './dialogue.mts'

// Preserve representative utterances as a contract for direct hand-off.
// A fixture can check routing, never the actual model's linguistic accuracy.
const turns = [
  'Trebaju mi dve osobe za utovar tri kutije, do sutra u pet, 1200 po satu.',
  'Ne 12 sati, nego 12 kvadrata. Naselje se zove Detelinara.',
  'Треба ми помоћ да однесем ствари из Ниша у Крагујевац.',
  'Нећу цену по сату, нека понуде. Може било када.',
  'Da, samo uveče. Možda subota?', 'Radim na daljinu, predmet može da se pošalje.',
  'Moleraj, ali ne radim gletovanje. Ne krečim plafone.',
  'Nudim gletovanje u celoj Vojvodini, kao fizičko lice.',
  'Imam jedno pitanje, gde posle mogu da vidim ocene?',
  '1','Da','Ne','Privatno','1200','Zašto je potrebno?','Pozdrav','Sutra','Po dogovoru.',
]
for(const role of ['NEED','WORKER'] as const) test(role+' no local shortcut for numbers, places, consent, revisions or greetings',async()=>{
  for (const [i,text] of turns.entries()) {
    let calls=0
    const reply='Pitanje iz modela ('+(i+1)+')?'
    const result=await runInterview({...base,role,text},async input=>{
      calls++
      const context=contextOf(input)
      assert.equal(context.text,text)
      assert.deepEqual(context.known.services,[])
      assert.equal(treeOf(input).count,base.catalog!.nodes.length)
      return envelope({status:'ASK',reply})
    })
    assert.equal(result.reply,reply)
    assert.deepEqual(result.facts,{services:[]})
    assert.equal(calls,1)
  }
})
