import assert from 'node:assert/strict'
import test from 'node:test'
import {
  acceptance, availableLanguages, canAccept, currentRef, localTrial, noticeProof, sameProof,
  type DocumentPair, type NoticeProof,
} from '../../src/auth/document-policy.ts'
import type { MarketPolicy } from '../../src/data/models.ts'

const live: MarketPolicy = {
  id:'HR', currency:'EUR', zone:'Europe/Zagreb', state:'LIVE', businessEnabled:false,
  termsVersion:'2.1', privacyVersion:'2027-01', documentLanguages:['hr','en','hr'],
}
const trial: MarketPolicy = { ...live,state:'TRIAL',termsVersion:'trial.1',privacyVersion:'trial.1' }
const value = { name:'  Test  ',market:live.id,adult:true,agreed:true }
const ref = currentRef(live,'hr')!
const docs: DocumentPair = {
  ...ref,termsHash:'1'.repeat(64),privacyHash:'f'.repeat(64),
  terms:'test terms',privacy:'test privacy',notice:'test notice',
}
const proof = noticeProof(ref,docs)!

test('trial keeps the two independent choices, with no fictitious delivery proof', () => {
  assert.equal(localTrial(trial),true)
  assert.equal(localTrial({ ...trial,termsVersion:'other' }),false)
  assert.equal(localTrial({ ...trial,state:'LIVE' }),false)
  assert.deepEqual(availableLanguages(trial),[])
  assert.equal(currentRef(trial,'hr'),undefined)
  assert.deepEqual(acceptance(value,'hr',trial),{
    ...value,name:'Test',language:'hr',termsVersion:'trial.1',privacyVersion:'trial.1',
  })
  assert.equal(acceptance({ ...value,proof },'hr',trial),undefined)
  for (const changed of [{ adult:false },{ agreed:false }]) {
    assert.equal(acceptance({ ...value,...changed },'hr',trial),undefined)
    assert.equal(acceptance({ ...value,...changed,proof },'hr',live),undefined)
  }
})

test('only the selected language and the exact current pair can unlock acceptance', () => {
  assert.deepEqual(availableLanguages(live),['hr','en'])
  assert.equal(currentRef(live,'sl'),undefined)
  assert.equal(currentRef({ ...live,documentLanguages:undefined },'hr'),undefined)
  assert.equal(currentRef({ ...live,privacyVersion:'trial.1' },'hr'),undefined)
  assert.equal(acceptance(value,'hr',live),undefined)
  assert.equal(acceptance({ ...value,proof },'en',live),undefined)
  assert.equal(acceptance({ ...value,proof,market:'BA' },'hr',live),undefined)
  assert.equal(canAccept({ ...live,privacyVersion:'2027-02' },'hr',proof),false)
  assert.equal(canAccept({ ...live,termsVersion:'2.2' },'hr',proof),false)
  assert.equal(canAccept({ ...live,documentLanguages:['en'] },'hr',proof),false)
  assert.equal(canAccept(live,'hr',{ ...proof,privacySeen:false } as unknown as NoticeProof),false)
})

test('missing or malformed documents, mismatched editions and changed digests fail closed', () => {
  assert.equal(noticeProof(ref,null),undefined)
  for (const altered of [
    { language:'en' as const }, { market:'BA' as const }, { termsVersion:'2.3' }, { privacyVersion:'old' },
    { privacyHash:'f'.repeat(63) }, { termsHash:'G'.repeat(64) }, { terms:' ' }, { privacy:'' }, { notice:'\n' },
  ]) assert.equal(noticeProof(ref,{ ...docs,...altered }),undefined)
  assert.equal(sameProof(proof,undefined),false)
  assert.equal(sameProof(proof,{ ...proof,termsHash:'e'.repeat(64) }),false)
  assert.equal(sameProof(proof,{ ...proof,privacyHash:'a'.repeat(64) }),false)
  assert.equal(sameProof(proof,{ ...proof }),true)
})

test('local registration and RPC carry references only, without body text or internal metadata', () => {
  const response = { ...docs,additional:'private' }
  assert.deepEqual(noticeProof(ref,response),{
    ...ref,termsHash:docs.termsHash,privacyHash:docs.privacyHash,privacySeen:true,
  })
  const untrusted = { ...proof,additional:'private' }
  assert.deepEqual(acceptance({ ...value,proof:untrusted },'hr',live),{
    ...value,...proof,name:'Test',
  })
})
