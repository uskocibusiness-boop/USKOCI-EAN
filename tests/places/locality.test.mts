import test from 'node:test'
import assert from 'node:assert/strict'
import { localityName } from '../../src/places/locality.ts'

test('the locality of the selected pin wins, without repeating city or writing street names', () => {
  assert.equal(localityName({city:'Нови Сад',area:'Детелинара'},'sr-Latn'),'Detelinara, Novi Sad')
  assert.equal(localityName({city:'Novi Sad',area:'Liman II'},'sr-Cyrl'),'Лиман II, Нови Сад')
  assert.equal(localityName({city:'Нови Сад',area:'Novi Sad'},'sr-Latn'),'Novi Sad')
  assert.equal(localityName({city:'Љиг'},'sr-Latn'),'Ljig')
  assert.equal(localityName({city:'Чачак'},'sr-Latn'),'Čačak')
  assert.equal(localityName({city:'Футог'},'sr-Latn'),'Futog')
  assert.equal(localityName({area:'Centar'},'sr-Latn'),'')
})
