import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'

const source = ts.transpileModule(readFileSync(new URL('../../src/data/edge.ts',import.meta.url),'utf8'),{
  compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS},
}).outputText

test('the verified interview token goes only in the invocation header, other calls retain SDK authentication',async()=>{
  const sent:unknown[] = []
  const functions = {async invoke(name:string,options:unknown) {
    sent.push(JSON.parse(JSON.stringify({name,options})))
    return {data:{id:'request'},error:null}
  }}
  const mod = {} as typeof import('../../src/data/edge')
  runInNewContext(source,{exports:mod,require:(path:string)=>{
    if (path==='./client') return {backend:()=>({functions})}
    if (path==='./rpc') return {Failure:Error}
    if (path==='expo/fetch' || path==='./interview-stream.ts') return {}
    throw Error('Unknown test import')
  }})
  const message = {text:'test'}
  await mod.invoke('interview',message,'synthetic-only')
  await mod.invoke('geo',message)
  assert.deepEqual(sent,[
    {name:'interview',options:{body:{text:'test'},headers:{Authorization:'Bearer synthetic-only'}}},
    {name:'geo',options:{body:{text:'test'}}},
  ])
  assert.deepEqual(message,{text:'test'})
})
