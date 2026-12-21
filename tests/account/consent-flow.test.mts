import assert from 'node:assert/strict'
import test from 'node:test'
import { acceptance, clearChoice, consentState, currentRef, noticeProof,
  type ConsentValue, type DocumentPair } from '../../src/auth/document-policy.ts'
import { previewDigest, previewPair } from '../../src/auth/document-preview.ts'
import type { MarketPolicy } from '../../src/data/models.ts'

const trial:MarketPolicy={
  id:'RS',currency:'RSD',zone:'Europe/Belgrade',state:'TRIAL',businessEnabled:false,
  termsVersion:'trial.1',privacyVersion:'trial.1',
}
const live:MarketPolicy={...trial,state:'LIVE',documentLanguages:['sr-Latn','en'],
  termsVersion:'terms.1',privacyVersion:'privacy.1'}
const original:ConsentValue={name:'Test',market:'RS',adult:true,agreed:false}
const language='sr-Latn'
function draft(edition='rs-proba.1') {
  const marker='NACRT ZA PROBU · '+edition
  return {market:'RS',language,preview:true,edition,version:'1.1',notice:'NACRT ZA PROBU · Obaveštenje',
    terms:[marker,'Uslovi','Probni uslovi.'].join('\n\n'),
    privacy:[marker,'Privatnost','Probna politika.'].join('\n\n')}
}

test('RS trial requires this exact locally delivered pair and never sends its stamp or texts',async()=>{
  const hash=await previewDigest(previewPair(draft())!)
  const check=consentState(original,trial,language,undefined,hash)
  assert.equal(check.ready,true)
  assert.equal(check.agreed,false)
  const accepted={...original,agreed:true,previewKey:check.previewKey}
  assert.equal(consentState(accepted,trial,language,undefined,hash).agreed,true)
  assert.equal(consentState(accepted,trial,language,undefined,hash).reset,false)
  assert.deepEqual(acceptance(accepted,language,trial),{
    ...original,agreed:true,language,termsVersion:'trial.1',privacyVersion:'trial.1',
  })
  assert.equal(acceptance({...accepted,previewKey:undefined},language,trial),undefined)
  assert.equal(acceptance({...accepted,previewKey:'invalid'},language,trial),undefined)
  assert.equal(acceptance(accepted,'sr-Cyrl',trial),undefined)
  assert.equal(acceptance(accepted,language,live),undefined)
  assert.equal(acceptance({...accepted,adult:false},language,trial),undefined)
})

test('withdrawal, a failed read or a language change clears the choice even when the same pair returns',async()=>{
  const hash=await previewDigest(previewPair(draft())!)
  const checked={...original,agreed:true,previewKey:language+':'+hash}
  for(const current of [
    consentState(checked,trial,language),
    consentState(checked,undefined,language,undefined,hash),
    consentState(checked,trial,'en',undefined,hash),
    consentState(checked,trial,'sr-Cyrl',undefined,hash),
    consentState(checked,live,language),
  ]) {
    assert.equal(current.agreed,false)
    assert.equal(current.reset,true)
  }
  const reset=clearChoice(checked)
  assert.equal(reset.adult,true)
  assert.equal(reset.previewKey,undefined)
  assert.equal(consentState(reset,trial,language,undefined,hash).agreed,false)
})

test('applying a changed trial notice, edition, version, terms or privacy needs a fresh choice',async()=>{
  const src=draft()
  const id=await previewDigest(previewPair(src)!)
  const accepted={...original,agreed:true,previewKey:language+':'+id}
  for(const replacement of [draft('rs-proba.2'),{...src,version:'1.2'},
    {...src,notice:src.notice+' Izmena.'},{...src,terms:src.terms+' Izmena.'},
    {...src,privacy:src.privacy+' Izmena.'}]) {
    const next=await previewDigest(previewPair(replacement)!)
    const result=consentState(accepted,trial,language,undefined,next)
    assert.equal(result.ready,true)
    assert.equal(result.agreed,false)
    assert.equal(result.reset,true)
  }
  assert.equal(previewPair({...src,privacy:''}),undefined)
  assert.equal(previewPair({...src,terms:undefined}),undefined)
  assert.equal(previewPair({...src,notice:'NACRT ZA PROBU ·   '}),undefined)
  assert.equal(previewPair({...src,terms:src.terms.replace('Uslovi','   ')}),undefined)
})

test('live form and continuation require the same presented proof, with both texts still available',()=>{
  const ref=currentRef(live,language)!
  const pair:DocumentPair={...ref,terms:'A',privacy:'B',notice:'C',
    termsHash:'1'.repeat(64),privacyHash:'2'.repeat(64)}
  assert.equal(consentState(original,live,language,pair).ready,false)
  const chosen={...original,proof:noticeProof(ref,pair),agreed:true}
  assert.equal(consentState(chosen,live,language,pair).agreed,true)
  for (const changed of [undefined,{...pair,privacy:''},{...pair,terms:''},
    {...pair,termsHash:'a'.repeat(64)},{...pair,privacyHash:'b'.repeat(64)},
    {...pair,termsVersion:'2'},{...pair,privacyVersion:'2'}]){
    const next=consentState(chosen,live,language,changed)
    assert.equal(next.ready,false)
    assert.equal(next.agreed,false)
    assert.equal(next.reset,true)
  }
  assert.equal(consentState(chosen,live,'en',pair).agreed,false)
  assert.equal(consentState(clearChoice(chosen),live,language,pair).ready,false)
})
