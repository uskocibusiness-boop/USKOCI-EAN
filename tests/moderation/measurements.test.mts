import assert from 'node:assert/strict'
import test from 'node:test'
import { privacyReason, scrubInterviewText } from '../../supabase/functions/_shared/moderation/privacy.ts'
import { respond, task } from '../interview/dialogue.mts'

test('quantities and calendar values survive the exchange without a second model call',async()=>{
  const details=[
    'Časovi 2 sata',
    'Часови 2 × 45 минута',
    'Časovi 2 osobe',
    'U ponedeljak, 20. 12. 2027. u 17 h.',
    'Površina 45 kvadrata.',
    'Ширина 100 cm',
    'Radovi 3 radnika',
    'Časovi 500–700 dinara',
    'Projekat interne ulice duge oko 370 metara.'
  ]
  for (const text of details) {
    assert.equal(privacyReason(text),undefined,text)
    assert.equal(privacyReason(text,'assistant'),undefined,text)
    assert.equal(scrubInterviewText(text,{role:'NEED',locationAllowed:true}).text,text)
    const result=await respond({...task,description:text,reply:text},{text,requestId:'measure',locationAllowed:true})
    assert.equal(result.facts.description,text)
    assert.equal(result.reply,text)
  }
})

test('measurements in a task do not authorize publishing a street, unit or contact',()=>{
  for (const text of [
    'Улица Пример 21, радови 3 радника',
    'Primerova 24/2',
    'Časovi 2 sata. Primerova 24.',
    'Probu radimo u Primerovoj 24.',
    'Ulica Omladine 24 sat vremena.',
    'Bulevar Omladine 24 metra do škole.',
    'Mihajla Pupina 25 kutija',
    'Kod Primerove 24 u 17 h.',
    'Ulica 12. aprila 24',
    'Adresa Časovi 2 sata'
  ]) {
    assert.equal(privacyReason(text),'PRIVATE_ADDRESS',text)
    assert.ok(privacyReason(text,'assistant'),text)
  }
  assert.equal(privacyReason('Površina 45 kvadrata. primer@example.invalid'),'CONTACT')
})
