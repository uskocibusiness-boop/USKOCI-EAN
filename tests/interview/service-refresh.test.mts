import test from 'node:test'
import assert from 'node:assert/strict'
import {runInterview,InterviewCatalog,type Catalog,type ServicePlan,type CatalogNode} from '../../supabase/functions/_shared/interview/index.ts'
import {catalogRef,indexCatalog,serviceMatches} from '../../supabase/functions/_shared/interview/catalog.ts'
import {reviewRequest,reviewServices,type Review} from '../../supabase/functions/_shared/interview/service-review.ts'
import {refreshServices} from '../../supabase/functions/_shared/interview/refresh-services.ts'
import {base,contextOf,envelope,ref,respond,job,task,treeOf} from './dialogue.mts'
import {seedCatalog} from './seed.mts'

const dance = seedCatalog.nodes.find(x=>x.label==='Časovi plesa')!
const newDance:CatalogNode={
  id:'424ad2fc-f51d-4abd-92c9-9ea4747d061c',parentId:dance.id,kind:'SERVICE',modes:['ON_SITE'],label:'Časovi latino plesa',
}
const updated:Catalog={version:seedCatalog.version+1,nodes:[...seedCatalog.nodes,newDance]}
const live=indexCatalog(updated)
const choice=catalogRef(newDance)
const plan=(label:string):ServicePlan=>({
  id:null,label,modes:['ON_SITE'],parentId:dance.id,path:[{kind:'SERVICE',label}],proposedAt:seedCatalog.version,
})
const review:Review={role:'NEED',services:[plan('Poduka iz latino plesa')],pending:[0]}
const single=(decision:string,ref='',index=0)=>({choices:[{index,decision,ref}]})

for (const role of ['NEED','WORKER'] as const) {
  test(role+' different parent in a new snapshot does not disable editing the draft',async()=>{
    const draft=await respond({...role==='WORKER'?job:task,services:[{
      ref:catalogRef(seedCatalog.nodes.find(x=>x.id===dance.parentId)!),
      modes:['ON_SITE'],path:[{kind:'SERVICE',label:newDance.label}],
      ...(role==='WORKER' && {capacity:'BUSINESS'}),
    }]},{role,businessEnabled:true})
    assert.equal(draft.facts.services[0]?.proposedAt,seedCatalog.version)
    const original=structuredClone(draft.facts)
    let calls=0
    const result=await runInterview({...base,role,businessEnabled:true,catalog:updated,facts:draft.facts},async req=>{
      calls++
      assert.equal(contextOf(req).known.services[0].revisit,true)
      assert.equal(treeOf(req).count,updated.nodes.length)
      return envelope({reply:'Možete da pregledate predlog.',intent:role==='NEED'?'REQUEST':'OFFER',status:'READY',
        services:[{ref:choice,path:[],modes:['ON_SITE'],...(role==='WORKER' && {replaceIndex:0,capacity:'BUSINESS'})}]})
    })
    assert.equal(calls,1)
    assert.equal(result.facts.services.length,1)
    assert.equal(result.facts.services[0]?.id,newDance.id)
    assert.equal(result.facts.services[0]?.capacity,role==='WORKER'?'BUSINESS':undefined)
    assert.equal(result.facts.services[0]?.proposedAt,undefined)
    assert.deepEqual(draft.facts,original)
    await assert.rejects(runInterview({...base,role,catalog:updated,facts:original,businessEnabled:true},async()=>
      envelope({status:'READY',intent:role==='NEED'?'REQUEST':'OFFER',reply:'Pogledajte.'})),/INCOMPLETE_FIELDS/)
  })
}

test('changing price on a second snapshot cannot silently certify a proposed service',async()=>{
  const first=await respond({...task,services:[{ref:catalogRef(dance),path:review.services[0]!.path,modes:['ON_SITE']}]})
  const next=await respond({payment:{mode:'OFFERS'}},{facts:first.facts,catalog:updated})
  assert.equal(next.facts.services[0]?.proposedAt,seedCatalog.version)
  assert.equal(next.facts.priceMode,'OFFERS')
  assert.equal(next.facts.services[0]?.id,null)
})

test('synonym, narrower skill and a different skill are separate semantic decisions',()=>{
  const original=structuredClone(review)
  const same=reviewServices(live,review,single('SAME',choice))!
  assert.deepEqual(same,[{id:newDance.id,label:newDance.label,modes:['ON_SITE']}])
  const narrower=reviewServices(live,{...review,services:[plan('Časovi salse')]},single('CHILD',choice))!
  assert.equal(narrower[0]?.parentId,newDance.id)
  assert.equal(narrower[0]?.proposedAt,live.version)
  assert.equal(narrower[0]?.id,null)
  const other=reviewServices(live,{...review,services:[plan('Časovi valcera')]},single('KEEP'))!
  assert.equal(other[0]?.parentId,dance.id)
  assert.equal(other[0]?.proposedAt,live.version)
  assert.equal(reviewServices(live,review,single('CLARIFY')),undefined)
  assert.deepEqual(review,original)
  assert.equal(serviceMatches(updated,newDance.id,dance.id,'ON_SITE'),true)
  assert.equal(serviceMatches(updated,dance.id,newDance.id,'ON_SITE'),false)
})

test('no reassignment by name or ID alone, and no partial replacement, excluded or overlapping offers',()=>{
  for(const payload of [single('SAME',newDance.id),single('SAME',newDance.label),single('SAME',ref('Gletovanje zidova')+'a'),
    single('SAME',newDance.id+'|Časovi valcera'),single('SAME',choice,1),single('ADD',choice),{choices:[]},
    {choices:[{...single('SAME',choice).choices[0],capacity:'PRIVATE'}]}])
    assert.throws(()=>reviewServices(live,review,payload))
  const offered:Review={...review,role:'WORKER',services:[{...review.services[0]!,capacity:'BUSINESS'}]}
  const actual=reviewServices(live,offered,single('SAME',choice))
  assert.equal(actual?.[0]?.capacity,'BUSINESS')
  assert.equal(reviewServices(live,{...offered,excludedServiceIds:[newDance.id]},single('SAME',choice)),undefined)
  const both:Review={...offered,services:[...offered.services,...actual!]}
  assert.equal(reviewServices(live,both,single('SAME',choice)),undefined)
})

test('public catalogue plus proposed skills only, without addresses, contacts or transcript',()=>{
  const input={...review,history:['hidden-history'],text:'hidden-message',
    services:[{...review.services[0]!,handoff:{required:true,localExchange:{countryCode:'RS',city:'hidden-address'}}}]}
  const req=reviewRequest(live,input)
  assert.equal(treeOf(req).count,updated.nodes.length)
  assert.doesNotMatch(JSON.stringify(req),/hidden-/)
  assert.equal(req.contents.length,1)
})

test('an acknowledged refresh is idempotent, paid once, and irrevocable ambiguity cannot publish',async()=>{
  for (const mode of ['initial','unchanged','superseded','unknown','ambiguous','conflict'] as const){
    let calls=0
    const phases:string[]=[]
    const cache=new InterviewCatalog()
    const state=await refreshServices(cache,async (phase,data)=>{
      phases.push(phase)
      if(phase==='service.read')return mode==='unchanged'?{state:'CURRENT'}:
        {...review,state:'REVIEW',catalog:updated,catalogVersion:live.version}
      if(phase==='service.reserve')return mode==='superseded'?{state:'RETRY'}:{state:'RESERVED',claim:'paid-once'}
      assert.equal(data.claim,'paid-once')
      if(mode==='initial') {
        assert.equal((data.services as ServicePlan[])[0]?.id,newDance.id)
        assert.equal(data.state,'CURRENT')
      } else assert.ok(!('services' in data))
      return {state:data.state as string}
    },reserve=>async()=>{
      if(!await reserve('gemini-test',20000)) throw Error('MODEL_BUDGET')
      calls++
      if(mode==='unknown') throw Error('MODEL_TIMEOUT')
      return envelope(mode==='ambiguous'?single('CLARIFY'):single('SAME',mode==='conflict'?newDance.id:choice))
    })
    assert.equal(calls,mode==='unchanged'||mode==='superseded'?0:1)
    assert.equal(state,mode==='superseded'?'RETRY':mode==='ambiguous'?'CLARIFY':
      mode==='unknown'||mode==='conflict'?'FAILED':'CURRENT')
    assert.equal(phases.length,mode==='unchanged'?1:mode==='superseded'?2:3)
  }
})

test('review diagnostics distinguish the model stage from a rejected commit without echoing values',async()=>{
  for (const [value,expected] of [
    [single('SAME','do-not-log'),'reference'],[single('KEEP','',9),'position'],
    [single('KEEP'),'commit'],[null,'model'],
  ] as const) {
    const issues:string[]=[]
    const state=await refreshServices(new InterviewCatalog(),async phase=>{
      if(phase==='service.read') return {...review,state:'REVIEW',catalog:updated,catalogVersion:live.version}
      return phase==='service.reserve'?{state:'RESERVED',claim:'private'}:{state:'FAILED'}
    },reserve=>async()=>{
      await reserve('gemini-test',20000)
      if (!value) throw Error('do-not-log')
      return envelope(value)
    },issue=>issues.push(issue))
    assert.equal(state,'FAILED')
    assert.deepEqual(issues,[expected])
  }
})

test('a broad skill supports same and child, and the root only anchors a new branch',()=>{
  const group=live.byId.get(dance.parentId!)!
  const root=updated.nodes.find(n=>n.kind==='ROOT')!
  assert.equal(group.kind,'SERVICE')
  for (const role of ['NEED','WORKER'] as const) {
    const skill={...plan('Poduka iz pokreta'),parentId:group.id,...(role==='WORKER'&&{capacity:'PRIVATE' as const})}
    const old={...review,role,services:[skill]}
    assert.deepEqual(reviewServices(live,old,single('CHILD',catalogRef(group))),[{...skill,proposedAt:live.version}])
    assert.equal(reviewServices(live,old,single('SAME',catalogRef(group)))?.[0]?.id,group.id)
    assert.throws(()=>reviewServices(live,old,single('SAME',catalogRef(root))))
    assert.equal(reviewServices(live,old,single('CHILD',catalogRef(root)))?.[0]?.parentId,root.id)
    const path:NonNullable<ServicePlan['path']>=[{kind:'GROUP',label:'Nova grupa pokreta'},...skill.path!]
    const nested={...skill,path}
    assert.deepEqual(reviewServices(live,{...old,services:[nested]},single('CHILD',catalogRef(group))),
      [{...nested,path:path.map(x=>({...x,kind:'SERVICE'})),proposedAt:live.version}])
  }
})
