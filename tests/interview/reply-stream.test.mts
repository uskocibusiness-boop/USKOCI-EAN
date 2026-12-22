import test from 'node:test'
import assert from 'node:assert/strict'
import { questionPreview, streamTurn } from '../../supabase/functions/_shared/interview/reply-stream.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { base, envelope } from './dialogue.mts'

const question='Da li želite da zadržite „isti raspored“?\nMoguće je i drugačije.'
const start={intent:'REQUEST',status:'ASK',map:null,reply:question}
const noError=()=>Response.json({error:'INTERRUPTED'},{status:503})

for (const role of ['NEED','WORKER'] as const) test('one complete safe preview before finishing '+role,async()=>{
  const props=(live:boolean)=>modelRequest({...base,role,previewQuestion:live}).request.generationConfig
    .responseJsonSchema as {properties:Record<string,unknown>;required:string[]}
  assert.deepEqual(props(true).properties,props(false).properties)
  assert.deepEqual(props(true).required,props(false).required)
  const prefix=role==='NEED'?start:{intent:'OFFER',status:'ASK',reply:question}
  const raw=JSON.stringify({...prefix,description:'Not for display'})
  const seen:string[]=[]
  const show=questionPreview({role},value=>seen.push(value))
  for(let i=1;i<=raw.length;i++) {
    show(raw.slice(0,i))
    if (i===JSON.stringify(prefix).length-1) assert.deepEqual(seen,[])
    if (i===JSON.stringify(prefix).length) assert.deepEqual(seen,[question])
  }
  assert.deepEqual(seen,[question])
  let done!:()=>void
  const wait=new Promise<void>(resolve=>{done=resolve})
  const response=streamTurn({role},async emit=>{
    emit(raw.slice(0,-10))
    await wait
    return Response.json({state:'DONE'})
  },noError)
  assert.match(response.headers.get('Content-Type')!,/^application\/x-ndjson/)
  assert.match(response.headers.get('Cache-Control')!,/no-store/)
  const reader=response.body!.getReader()
  const read=async()=>JSON.parse(new TextDecoder().decode((await reader.read()).value))
  assert.deepEqual(await read(),{type:'preview',text:question})
  done()
  assert.deepEqual(await read(),{type:'result',value:{state:'DONE'}})
  assert.equal((await reader.read()).done,true)
})

test('no technical fields, partial contact, map alternatives or premature card in a preview',()=>{
  const raw=[
    {...start,status:'READY'}, {...start,status:'BLOCK'}, {...start,status:'REVIEW'},
    {...start,map:{action:'SEARCH',ifSeveral:question}}, {missing:[start]}, {data:JSON.stringify(start)},
    {intent:'REQUEST',status:'ASK',reply:question},
    {...start,reply:'Kontakt je 064 111 2222.'}, {...start,reply:'test@example.com'},
    {...start,reply:'   '}, {...start,reply:'a'.repeat(4001)},
  ]
  for(const value of raw){
    const text=JSON.stringify(value)
    const show=questionPreview({role:'NEED'},()=>assert.fail('unsafe preview'))
    for (let i=1;i<text.length;i+=9) show(text.slice(0,i))
    show(text)
  }
  const show=questionPreview({role:'NEED',facts:{services:[],locations:['Novi Sad'],
    mapRequest:{turnId:'before',queries:['Trg slobode 11, Novi Sad']}}},
    ()=>assert.fail('private map'))
  show(JSON.stringify({...start,reply:'Da li je Trg slobode 11 blizu?' }))
})

test('reader cancellation cannot prevent the single final receipt',async()=>{
  let finished=0
  let done!:()=>void
  const wait=new Promise<void>(resolve=>{done=resolve})
  const response=streamTurn({role:'NEED'},async emit=>{
    await wait
    emit(JSON.stringify(start))
    finished++
    return Response.json({state:'DONE'})
  },noError)
  await response.body!.cancel()
  done()
  await wait
  assert.equal(finished,1)
})

test('a reference to a field cannot replace a real title on a budget change',async()=>{
  const before='Časovi plesa za dvoje'
  const data={...base,previewQuestion:true,facts:{services:[],title:before,description:'Želimo privatne časove.'}}
  const patch={...start,missing:['time'],payment:{mode:'MY_PRICE',minor:240000,currency:'RSD',basis:'TOTAL'}}
  let retries=0
  const result=await runInterview(data,async()=>envelope({...patch,title:':field_token'}),
    undefined,undefined,feedback=>{
      assert.equal(feedback.section,'title')
      retries++
      return async()=>envelope({...patch,title:null})
    })
  assert.equal(retries,1)
  assert.equal(result.facts.title,before)
  assert.equal(result.facts.price?.minor,240000)
  assert.equal(data.facts.title,before)
})
