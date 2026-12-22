import assert from 'node:assert/strict'
import test from 'node:test'
import { extraPages, previewDocument, previewPair, previewLanguage, previewHeading, previewMarket, type PreviewPage } from '../../src/auth/document-preview.ts'
import { currentRef, noticeProof, type DocumentPair } from '../../src/auth/document-policy.ts'
import type { MarketPolicy } from '../../src/data/models.ts'

const policy:MarketPolicy={id:'RS',currency:'RSD',zone:'Europe/Belgrade',businessEnabled:false,state:'TRIAL',
  termsVersion:'trial.1',privacyVersion:'trial.1'}
const edition='rs-proba.2026.12.20.1'
const marker='NACRT ZA PROBU · '+edition
const keys=['terms','privacy',...extraPages] as const
const sample={market:'RS',language:'sr-Latn',preview:true,edition,notice:'NACRT ZA PROBU · Primer obaveštenja.',
  ...Object.fromEntries(keys.map(name=>[name,[marker,name,'1. Naslov','Probni tekst.'].join('\n\n')])) as Record<typeof keys[number],string>}

test('only the predefined Serbian trial can ask for a preview',()=>{
  assert.equal(previewMarket(policy),true)
  assert.equal(previewMarket({...policy,id:'BA'}),false)
  assert.equal(previewMarket({...policy,state:'LIVE'}),false)
  assert.equal(previewMarket({...policy,termsVersion:'rs.1'}),false)
  assert.equal(previewMarket(undefined),false)
  assert.equal(currentRef(policy,'sr-Latn'),undefined)
})

test('seven sections retain their exact source text and do not enter a proof',()=>{
  const preview=previewDocument(sample)
  assert.ok(preview)
  for (const key of keys) {
    const page:PreviewPage=preview.pages[key]
    assert.equal([marker,page.title,...page.paragraphs].join('\n\n'),sample[key as keyof typeof sample])
    assert.ok(previewHeading(page.paragraphs[0]))
    assert.equal(previewHeading(page.paragraphs[1]),false)
  }
  assert.equal(noticeProof({market:'RS',language:'sr-Latn',termsVersion:'release',privacyVersion:'release'},
    sample as unknown as DocumentPair),undefined)
})

test('the preview fails closed on mixed editions, partial text, identifiers or active markup',()=>{
  for (const changed of [{preview:false},{language:'en'},{market:'BA'},{edition:'trial.1'},
    {edition:'rs-proba.2'},{notice:'Uklonjena oznaka'},{notice:'NACRT ZA PROBU · '+'a'.repeat(641)},
    {terms:marker+'\n\nSamo naslov'},{privacy:marker+'\n\nNaslov\n\n<iframe>'},
    {site:marker+'\n\nNaslov\n\ntext@example.invalid'},...keys.map(key=>({[key]:undefined}))]) {
    assert.equal(previewDocument({...sample,...changed}),undefined)
  }
  assert.equal(previewDocument(null),undefined)
})

test('the two app documents have a single edition and the requested language, separate from the old portal',()=>{
  const {market,language,edition,preview,terms,privacy,notice}=sample
  const sr={market,language,edition,preview,notice,terms:terms+' kontakt@uskoci.rs.',
    privacy:privacy+' privatnost@uskoci.rs, office@poverenik.rs.'}
  const parsed=previewPair(sr,'sr-Latn')
  assert.ok(parsed)
  assert.deepEqual(Object.keys(parsed.pages),['terms','privacy'])
  for (const language of ['sr-Latn','en'] as const) {
    const value=previewPair({...sr,language,version:'1.4'},language)
    assert.equal(value?.edition,edition)
    assert.equal(value?.version,'1.4')
    assert.equal(value?.notice,notice.slice('NACRT ZA PROBU · '.length))
    assert.ok(value && !('label' in value))
    assert.equal(previewPair({...sr,language,preview:false},language),undefined)
  }
  assert.equal(parsed.pages.privacy.paragraphs.at(-1)?.endsWith('office@poverenik.rs.'),true)
  assert.equal(previewLanguage('sr-Cyrl'),'sr-Latn')
  assert.equal(previewPair(sr,'en'),undefined)
  assert.equal(previewPair({...sr,language:'en'},'en')?.language,'en')
  for(const value of [undefined,sr.terms.replace(edition,'other.4'),sr.terms+'<strong>',sr.terms+' a@invalid.org',
    sr.terms+' kontakt@uskoci.rs.example.org',sr.terms+' badkontakt@uskoci.rs']) {
    assert.equal(previewPair({...sr,terms:value}),undefined)
  }
})
