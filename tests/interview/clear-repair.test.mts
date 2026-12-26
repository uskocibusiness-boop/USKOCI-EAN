import test from 'node:test'
import assert from 'node:assert/strict'
import { runInterview, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { questionPreview } from '../../supabase/functions/_shared/interview/reply-stream.ts'
import { base, contextOf, envelope } from './dialogue.mts'
import { checkedDecision } from './schema.mts'

const row=(label:string,mode:'ON_SITE'|'REMOTE')=>{
  const item=base.catalog!.nodes.find(n=>n.label===label)!
  return {id:item.id,label,modes:[mode]}
}
const known:InterviewInput={...base,text:'Uklonite cenu.',facts:{
  intent:'REQUEST',services:[row('Ilustracija','REMOTE')],title:'Crtež za herbarijum',
  description:'Nacrtajte biljku.',people:1,schedule:{kind:'FLEXIBLE'},priceMode:'OFFERS',
}}
const ready={intent:'REQUEST',status:'READY',reply:'Pogledajte podatke.'}
const ask={intent:'REQUEST',status:'ASK',missing:['payment'],reply:'Koju cenu želite?'}

test('a rejected clear is optional evidence and is never applied on behalf of a repair',async()=>{
  for(const copy of [false,true]) for(const repeat of [false,true]){
    const edit=copy?{description:'Nacrtajte biljku u boji.',title:'Crtež za herbarijum'}:{}
    const input=copy?{...known,text:'Neka bude u boji. Uklonite cenu.'}:known
    const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
      {...ready,...edit,clear:['price']})),undefined,undefined,feedback=>async(req,withoutChanges)=>{
      assert.deepEqual(feedback.absent,['payment'])
      assert.equal('previousClear' in feedback,false)
      const ctx=contextOf(req)
      assert.equal(ctx.known.payment.mode,'OFFERS')
      assert.deepEqual(ctx.previousClear,['price'])
      assert.equal(!!ctx.previousChanges,copy)
      assert.ok(withoutChanges)
      const plain=contextOf(withoutChanges())
      assert.equal(plain.previousChanges,undefined)
      assert.equal(plain.previousClear,undefined)
      assert.deepEqual(plain.known,ctx.known)
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,
        {...ask,payment:null,...edit,...(repeat?{clear:['price']}:{})}))
    })
    assert.equal(result.facts.priceMode,repeat?undefined:'OFFERS')
    assert.equal(result.facts.description,copy?edit.description:known.facts!.description)
    assert.equal(known.facts!.priceMode,'OFFERS')
  }
})

test('only names of valid removals travel to a route correction, without the previous lookup',async()=>{
  const input:InterviewInput={...known,text:'Uklonite mesto i cenu.',locationAllowed:false,
    facts:{...known.facts!,services:[row('Krečenje zidova','ON_SITE')],locations:['Novi Sad'],
      title:'Krečenje zida',description:'Okrečite zid.',mapRequest:{turnId:'before',queries:['PRIVATE_BARRIER']}}}
  const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    {...ready,clear:['places','price']})),undefined,undefined,()=>async req=>{
    assert.doesNotMatch(JSON.stringify(req),/PRIVATE_BARRIER/)
    assert.deepEqual(contextOf(req).previousClear,['places','price'])
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...ask,clear:['price']}))
  })
  assert.deepEqual(result.facts.locations,['Novi Sad'])
  assert.equal(result.facts.priceMode,undefined)
})

test('profile removals remain inside their original group and need a fresh decision',async()=>{
  const input:InterviewInput={...base,role:'WORKER',text:'Zadržite samo prvu ponudu i uklonite opis.',
    facts:{intent:'OFFER',bio:'Unosim podatke.',services:['Unos podataka','Ilustracija'].map(label=>
      ({...row(label,'REMOTE'),capacity:'PRIVATE'}))}}
  const offer={intent:'OFFER',status:'READY',reply:'Pogledajte radni profil.'}
  const profile={removeIndices:[0,1],services:[],clear:['bio'],bio:null}
  for(const removeBio of [false,true]){
    const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
      {...offer,profile})),undefined,undefined,()=>async req=>{
      const ctx=contextOf(req)
      assert.equal(ctx.previousClear,undefined)
      assert.deepEqual(ctx.previousChanges,profile)
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,
        {...offer,profile:{removeIndices:[1],services:[],bio:null,...(removeBio?{clear:['bio']}:{})}}))
    })
    assert.deepEqual(result.facts.services,[input.facts!.services[0]])
    assert.equal(result.facts.bio,removeBio?undefined:input.facts!.bio)
  }
})

test('a removal before the question preserves normal ASK previews without exposing keys',async()=>{
  for(const clear of [undefined,['price']]){
    const seen:string[]=[]
    const show=questionPreview(known,s=>seen.push(s))
    await runInterview(known,async req=>{
      const schema=req.generationConfig.responseJsonSchema
      const decision=checkedDecision(schema,{...ask,...(clear&&{clear})})
      const message=Object.fromEntries(Object.keys(schema.properties as object)
        .filter(k=>k in decision).map(k=>[k,decision[k]]))
      const raw=JSON.stringify(message)
      if(clear) assert.ok(raw.indexOf('"clear"')<raw.indexOf('"reply"'))
      for(let i=1;i<=raw.length;i++) show(raw.slice(0,i))
      return envelope(message)
    })
    assert.equal(show.delivered(),ask.reply)
    assert.ok(seen.length>1&&seen.every(s=>ask.reply.startsWith(s)))
  }
})

test('unexpected or repeated names never become a removal hint',async()=>{
  for (const clear of [['price','price'],['price','PRIVATE_BARRIER']]){
    const result=await runInterview(known,async()=>envelope({...ready,task:null,clear}),undefined,undefined,
      ()=>async req=>{
        assert.equal(contextOf(req).previousClear,undefined)
        assert.doesNotMatch(JSON.stringify(req),/PRIVATE_BARRIER/)
        return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...ask,payment:null}))
      })
    assert.equal(result.facts.priceMode,'OFFERS')
  }
})
