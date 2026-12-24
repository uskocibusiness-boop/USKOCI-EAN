import test from 'node:test'
import assert from 'node:assert/strict'
import { documentParts, privacyEmail } from '../../src/auth/document-links.ts'
import { consent } from '../../src/i18n/strings/consent.ts'
import { createTranslator, languages } from '../../src/region/index.ts'

test('unfinished setup links only to the public privacy mailbox in every language',()=>{
  const translator=createTranslator(consent)
  for (const language of languages) {
    const text=translator(language,'Za kopiju podataka ili brisanje naloga pišite na {email}.',{email:privacyEmail})
    const parts=documentParts(text)
    assert.equal(parts.map(part=>part.text).join(''),text)
    assert.deepEqual(parts.flatMap(part=>part.url??[]),['mailto:privatnost@uskoci.rs'])
  }
})

test('approved contact and regulator links preserve the displayed paragraph and punctuation',()=>{
  const source='Privatnost (privatnost@uskoci.rs). Kontakt: kontakt@uskoci.rs, office@poverenik.rs; https://poverenik.rs/kontakt/.'
  const parts=documentParts(source)
  assert.equal(parts.map(part=>part.text).join(''),source)
  assert.deepEqual(parts.flatMap(p=>p.url ?? []),[
    'mailto:privatnost@uskoci.rs','mailto:kontakt@uskoci.rs',
    'mailto:office@poverenik.rs','https://poverenik.rs/kontakt/',
  ])
})

test('plain text only until a complete destination in the legal pair matches',()=>{
  for (const text of ['', 'Predlog', 'https://www.poverenik.rs.example.com', 'novi-kontakt@uskoci.rs',
    'https://ai.google.dev/gemini-api/terms?next=other', 'mailto:kontakt@uskoci.rs',
    'privatnost@uskoci.rs?cc=second@example.com','http://poverenik.rs/kontakt/', 'https://user@www.poverenik.rs',
    'https://poverenik.rs/kontakt/#other', 'https://www.poverenik.rs\u200e', 'javascript:alert(1)']) {
    assert.deepEqual(documentParts(text),[{text}])
  }
  for (const url of ['https://ai.google.dev/gemini-api/terms','https://ai.google.dev/gemini-api/docs/usage-policies',
    'https://www.poverenik.rs']) {
    assert.deepEqual(documentParts('('+url+')'),[{text:'('},{text:url,url},{text:')'}])
  }
})
