import assert from 'node:assert/strict'
import test from 'node:test'
import path from 'node:path'
import { renderTrialSite, filenames } from '../../web/legal/render.mjs'
import { extraPages, previewDocument, type PreviewPage } from '../../src/auth/document-preview.ts'

const names=['terms','privacy',...extraPages] as const
const marker='NACRT ZA PROBU · rs-proba.3'
const values=Object.fromEntries(names.map(name=>[name,
  [marker,'Stranica '+name,'1. Uvod','Dogovor & „Podrška“','Tekst sa čćžšđ.'].join('\n\n')]))
const fixture={market:'RS',language:'sr-Latn',preview:true,edition:'rs-proba.3',
  notice:'NACRT ZA PROBU · Izdvojeni primer.',...values}

test('all seven Serbian trial pages use identical app paragraphs and local links',()=>{
  const app=previewDocument(fixture)
  assert.ok(app)
  const site=renderTrialSite(fixture)
  const resources=new Set([...Object.keys(site),'assets/pravni.css','assets/full.webp','brand/USKOCI_favicon_64.png'])
  assert.equal(Object.keys(site).length,8)
  for (const name of names) {
    const doc:PreviewPage=app.pages[name]
    const page=site['legal/'+filenames[name]+'.html']
    const content=[...page.matchAll(/ data-document-text>([^<]*)<\//g)].map(x=>x[1].replaceAll('&amp;','&'))
    assert.deepEqual(content,[marker,doc.title,...doc.paragraphs])
    assert.equal(content.join('\n\n'),values[name])
    assert.match(page,/Dogovor &amp;/)
  }
  for (const [filename,html] of Object.entries(site)) {
    assert.doesNotMatch(html,/https?:|mailto:|tel:|<script|<form|<iframe|onclick=/i)
    assert.match(html,/noindex/)
    assert.match(html,/connect-src 'none'/)
    for (const link of html.matchAll(/(?:href|src)="([^"]+)"/g)) {
      assert.ok(resources.has(path.posix.join(path.posix.dirname(filename),link[1])))
    }
  }
})

test('a missing page, a different edition or active content cannot render a trial site',()=>{
  for (const data of [{market:'other'},{preview:false},{deletion:undefined},{edition:'trial.1'},
    {terms:values.terms+'<script>'},{notice:'Contact someone@example.invalid'}]) {
    assert.throws(()=>renderTrialSite({...fixture,...data}))
  }
})
