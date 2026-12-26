import test from 'node:test'
import assert from 'node:assert/strict'
import { questionPreview, streamTurn } from '../../supabase/functions/_shared/interview/reply-stream.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { base, envelope } from './dialogue.mts'
import { checkedDecision } from './schema.mts'

const question='Da li želite da zadržite „isti raspored“?\nMoguće je i drugačije.'
const start={intent:'REQUEST',status:'ASK',reply:question}
const noError=()=>Response.json({error:'INTERRUPTED'},{status:503})

test('only a root question can stream, even when the changes precede the decision',()=>{
  for(const role of ['NEED','WORKER'] as const) {
    const task={description:'Interno. Primer polja "reply": "ne prikazuj"'}
    const body=role==='NEED'?{intent:'REQUEST',task}:{intent:'OFFER',profile:null}
    const seen:string[]=[]
    const show=questionPreview({role},value=>seen.push(value))
    const raw=JSON.stringify({...body,status:'ASK',reply:question})
    for(let i=1;i<=raw.length;i++) show(raw.slice(0,i))
    assert.equal(seen[0],'Da')
    assert.equal(seen.at(-1),question)
    assert.ok(seen.every(part=>question.startsWith(part)))
    const nested=JSON.stringify({intent:body.intent,status:'ASK',task:{reply:question}})
    const hidden=questionPreview({role},()=>assert.fail('nested reply'))
    for(let i=1;i<=nested.length;i++) hidden(nested.slice(0,i))
  }
})

for (const role of ['NEED','WORKER'] as const) test('one complete safe preview before finishing '+role,async()=>{
  const props=(live:boolean)=>modelRequest({...base,role,previewQuestion:live}).request.generationConfig
    .responseJsonSchema as {properties:Record<string,unknown>;required:string[]}
  assert.deepEqual(props(true).properties,props(false).properties)
  assert.deepEqual(props(true).required,props(false).required)
  assert.deepEqual(props(true).required,['intent',role==='NEED'?'task':'profile','status','reply'])
  if(role==='NEED') assert.deepEqual(Object.keys(props(true).properties).slice(0,5),['intent','task','clear','status','reply'])
  assert.ok(!('map' in props(true).properties))
  const prefix=role==='NEED'?start:{intent:'OFFER',status:'ASK',profile:null,reply:question}
  const raw=JSON.stringify({...prefix,...(role==='NEED'?{task:{description:'Not for display'}}:{missing:['places']})})
  const seen:string[]=[]
  const show=questionPreview({role},value=>seen.push(value))
  for(let i=1;i<=raw.length;i++) {
    show(raw.slice(0,i))
    if (i===JSON.stringify(prefix).length-1) assert.notEqual(seen.at(-1),question)
    if (i===JSON.stringify(prefix).length) assert.equal(seen.at(-1),question)
  }
  assert.equal(seen[0],'Da')
  assert.equal(seen.at(-1),question)
  assert.ok(seen.length>2 && seen.every((p,i)=>question.startsWith(p) && (!i || p.length>seen[i-1]!.length)))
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

test('no technical fields, map alternatives or premature card in a preview',()=>{
  const raw=[
    {...start,status:'READY'}, {...start,status:'BLOCK'}, {...start,status:'REVIEW'},
    {map:{action:'SEARCH'},...start}, {missing:[start]}, {data:JSON.stringify(start)},
    {...start,reply:{action:'SEARCH',stops:[{city:'Niš',lookup:{phrase:'Trg slobode'}}],next:'time'}},
    {...start,reply:{action:'RESUME',city:'Niš',next:'payment'}},
    {...start,reply:{action:'PICK',stops:[{city:'Niš'}],question,next:'people'}},
    {...start,reply:{action:'DETAIL',stops:[{city:'Niš'}],question,next:'duration'}},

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
    value=>seen.push(value))
  const seen:string[]=[]
  const previous=JSON.stringify({...start,reply:'Da li je Trg slobode 11 blizu?' })
  for(let i=1;i<=previous.length;i++) show(previous.slice(0,i))
  assert.equal(seen.at(-1),'Da li je Trg slobode 11 blizu?')
  assert.equal(show.delivered(),seen.at(-1))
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
  const result=await runInterview(data,async request=>envelope(checkedDecision(
    request.generationConfig.responseJsonSchema,{...patch,title:':field_token'})),
    undefined,undefined,feedback=>{
      assert.equal(feedback.section,'title')
      retries++
      return async request=>envelope(checkedDecision(request.generationConfig.responseJsonSchema,{...patch,title:null}))
    })
  assert.equal(retries,1)
  assert.equal(result.facts.title,before)
  assert.equal(result.facts.price?.minor,240000)
  assert.equal(data.facts.title,before)
})

test('word boundaries are real input, not a typewriter over a completed JSON answer',()=>{
  const api='{"intent":"REQUEST","status":"ASK","reply":"'
  const seen:string[]=[]
  const show=questionPreview({role:'NEED'},s=>seen.push(s))
  show(api+'Који')
  assert.deepEqual(seen,[])
  show(api+'Који д')
  assert.deepEqual(seen,['Који'])
  show(api+'Који дан Вам ')
  assert.deepEqual(seen,['Који','Који дан Вам'])
  show(api+'Који дан Вам одговара?", "task":')
  assert.equal(seen.at(-1),'Који дан Вам одговара?')
  show(api+'Који дан Вам одговара?", "task":{"title":"privatno"}}')
  assert.equal(seen.length,3)
  assert.equal(show.delivered(),'Који дан Вам одговара?')
})

test('an unfinished or withdrawn preview is never a question for a later correction',()=>{
  for (const suffix of ['a'.repeat(4001),String.raw`neispravna\y`]) {
    const api='{"intent":"REQUEST","status":"ASK","reply":"Da li je ovo '
    const seen:string[]=[]
    const show=questionPreview({role:'NEED'},s=>seen.push(s))
    show(api)
    assert.deepEqual(seen,['Da li je ovo'])
    assert.equal(show.delivered(),'')
    show(api+suffix+'","task":')
    assert.deepEqual(seen,['Da li je ovo'])
    assert.equal(show.delivered(),'')
  }
})

test('escaped quotes and numbers stream intact without leaking fields or split escapes',()=>{
  for(const sentence of ['Uz "isti termin" ide i prevoz? 🪑','Da li je i petak u redu?\nAko jeste, kada?']){
    const seen:string[]=[]
    const show=questionPreview({role:'NEED'},s=>seen.push(s))
    const raw=JSON.stringify({...start,reply:sentence,title:'interno'}).replace('🪑','\\ud83e\\ude91')
    for(let n=1;n<=raw.length;n++) show(raw.slice(0,n))
    assert.equal(seen.at(-1),sentence)
    assert.ok(seen.every(p=>sentence.startsWith(p) && !/[\ud800-\udfff]/u.test(p)))
  }
  for(const contact of ['Od 15 do 17, ukupno 2.000 dinara?', 'Kontakt je 064 111 2222.', 'Pišite na test@example.com.', 'Stan 42, šifra 7777.']) {
    const raw=JSON.stringify({...start,reply:contact,task:{title:'ne prikazuj'}})
    const seen:string[]=[]
    const show=questionPreview({role:'NEED'},s=>seen.push(s))
    for(let n=1;n<=raw.length;n++)show(raw.slice(0,n))
    assert.ok(seen.every(p=>contact.startsWith(p)))
    assert.equal(show.delivered(),contact)
    assert.equal(seen.at(-1),contact)
  }
})
