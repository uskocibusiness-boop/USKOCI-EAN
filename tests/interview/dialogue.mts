import assert from 'node:assert/strict'
import { catalogRef, indexCatalog } from '../../supabase/functions/_shared/interview/catalog.ts'
import { runInterview, type GeminiRequest, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { seedCatalog } from './seed.mts'

export const base: InterviewInput = {
  role:'NEED', market:'RS', currency:'RSD', language:'sr-Latn', timeZone:'Europe/Belgrade',
  now:'2026-12-20T12:00:00Z', text:'Treba mi krečenje u Novom Sadu.', catalog:seedCatalog,
}
export const usage = { promptTokenCount: 7500, candidatesTokenCount: 122, thoughtsTokenCount: 14, totalTokenCount: 7636 }
export function envelope(data: unknown, finishReason = 'STOP', metadata: unknown = usage) {
  return {
    candidates:[{finishReason, content:{parts:[{thought:true,text:'internal'}, {text:JSON.stringify(data)}]}}],
    usageMetadata:metadata,
  }
}

export function treeOf(body: GeminiRequest) {
  const prefix = body.systemInstruction.parts[0]!.text
  const tree = prefix.split('\n').filter(line=>line.startsWith('{') && line.includes('"root":'))
  assert.equal(tree.length,1,'expected one complete catalog')
  type Branch=[string,string,Branch[]?]
  const {version,count,root}=JSON.parse(tree[0]!) as {version:number,count:number,root:Branch}
  const rows:[string,number|null,string][]=[]
  function collect([ref,modes,children]:Branch,parent:number|null) {
    const code=Number(ref.split('|')[0])
    assert.ok(Number.isSafeInteger(code))
    rows.push([ref,parent,modes])
    children?.forEach(child=>collect(child,code))
  }
  collect(root,null)
  assert.equal(rows.length,count)
  return {version,count,rows}
}

export function contextOf(body: GeminiRequest) {
  const context=JSON.parse(body.contents.at(-1)!.parts.at(-1)!.text)
  const history=body.contents.slice(0,-1).map(t=>t.role==='user'
    ? {role:'user',text:JSON.parse(t.parts[0]!.text).text}
    : {role:'assistant',text:t.parts[0]!.text})
  return {...context,history}
}

export function ref(label:string) {
  const row = indexCatalog(seedCatalog).rows.find(r=>r.label===label)
  assert.ok(row,label)
  return catalogRef(row)
}

export const task = {
  status:'READY', intent:'REQUEST', reply:'Pogledajte pripremljen zadatak.',
  services:[{ref:ref('Krečenje zidova'),modes:['ON_SITE']}],
  title:'Krečenje zidova',description:'Potrebno je okrečiti hodnik od 12 m².',
  time:{kind:'FLEXIBLE'},places:['Novi Sad'],people:1,payment:{mode:'MY_PRICE',currency:'RSD',minor:600000,basis:'TOTAL'},
}
export const job = {
  status:'READY', intent:'OFFER', reply:'Možete da pregledate svoj radni profil.',
  services:[{ref:ref('Molerski radovi'),modes:['ON_SITE'],capacity:'PRIVATE'}],
  places:['Vojvodina'],bio:{action:'WRITE',text:'Bavim se molerskim radovima.'},
}

// Deliberately explicit fixtures. They exercise transport and contract, not
// whether a live language model would choose the same service or wording.
export async function respond(patch: Record<string,unknown>, input: Partial<InterviewInput> = {}) {
  let calls = 0
  const result = await runInterview({...base,...input},async () => {
    calls++
    return envelope({intent:input.role==='WORKER'?'OFFER':'REQUEST',status:'ASK',reply:'Šta biste želeli da izmenite?',...patch})
  })
  assert.equal(calls,1)
  return result
}
