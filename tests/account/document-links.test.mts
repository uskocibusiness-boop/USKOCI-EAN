import test from 'node:test'
import assert from 'node:assert/strict'
import { documentParts } from '../../src/auth/document-links.ts'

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
