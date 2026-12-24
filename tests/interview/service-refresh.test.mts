import test from 'node:test'
import assert from 'node:assert/strict'
import {runInterview,InterviewCatalog,type Catalog,type ServicePlan,type CatalogNode} from '../../supabase/functions/_shared/interview/index.ts'
import {catalogRef,indexCatalog,refFor,serviceMatches} from '../../supabase/functions/_shared/interview/catalog.ts'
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
const choice=refFor(live,newDance.id)!
const plan=(label:string):ServicePlan=>({
  id:null,label,modes:['ON_SITE'],parentId:dance.id,path:[{kind:'SERVICE',label}],proposedAt:seedCatalog.version,
})
const review:Review={role:'NEED',services:[plan('Poduka iz latino plesa')],pending:[0]}
const single=(decision:string,ref='',index=0)=>({choices:[{index,decision,ref}]})

for (const role of ['NEED','WORKER'] as const) {
  test(role+' a side question keeps the reviewed draft when another user just accepted the same path',async()=>{
    const intent:'REQUEST'|'OFFER'=role==='NEED'?'REQUEST':'OFFER'
    const offer=plan(newDance.label)
    if (role==='WORKER') offer.capacity='PRIVATE'
    const input={...base,role,catalog:updated,businessEnabled:true,
      facts:{intent,services:[offer]},text:'Ko može da mi pošalje poruku?'}
    const original=structuredClone(input.facts)
    const delta=role==='NEED'?{task:null}:{profile:null}
    const aside=await runInterview(input,async req=>{
      assert.equal(contextOf(req).known.services[0].ref,choice)
      return envelope({intent:'TALK',status:'ASK',reply:'Autor može da započne razgovor iz prijave.',...delta})
    })
    assert.deepEqual(aside.facts,{...original,intent:'TALK'})
    assert.deepEqual(input.facts,original)
    const question=await runInterview({...input,text:'Želim nešto da izmenim.'},async()=>
      envelope({intent,status:'ASK',reply:'Šta želite da promenite?',...delta}))
    assert.equal(question.status,'ASK')
    assert.equal(question.facts.intent,intent)
    assert.equal(question.facts.services[0]?.id,newDance.id)
  })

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
      assert.equal(contextOf(req).known.services[0].existingRef,choice)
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

test('review uses the current canonical key, never a stale ID, an alias or a partial or overlapping replacement',()=>{
  for(const payload of [single('SAME',newDance.id),single('SAME','1000|'+newDance.label),single('SAME','časove engleskog'),
    single('SAME',ref('Gletovanje zidova')+'a'),
    single('SAME',newDance.id+'|Časovi valcera'),single('SAME',choice,1),single('ADD',choice),{choices:[]},
    {choices:[{...single('SAME',choice).choices[0],capacity:'PRIVATE'}]}])
    assert.throws(()=>reviewServices(live,review,payload))
  const offered:Review={...review,role:'WORKER',services:[{...review.services[0]!,capacity:'BUSINESS'}]}
  const actual=reviewServices(live,offered,single('SAME',choice))
  assert.equal(actual?.[0]?.capacity,'BUSINESS')
  assert.equal(actual?.[0]?.id,newDance.id)
  assert.equal(choice,newDance.label)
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
    assert.equal(phases.length,mode==='unchanged'?1:mode==='superseded'?4:3)
  }
})

test('one catalogue race before a reservation rechecks the same draft without repeating a model call',async()=>{
  const next={...updated,version:updated.version+1}
  for(const mode of ['success','resolved','denied','session','edited','expired','uncertain','racedAgain','paid'] as const) {
    let calls=0, reads=0, claims=0, finishes=0
    const phases:string[]=[]
    const run=refreshServices(new InterviewCatalog(),async (phase,data)=>{
      phases.push(phase)
      if(phase==='service.read') {
        reads++
        if (reads===2) {
          assert.equal(data.catalogVersion,updated.version)
          if (mode==='resolved') return {state:'CURRENT'}
          if (mode==='session') throw Error('SESSION_EXPIRED')
          if (mode==='edited') throw Error('STALE')
          if (mode==='expired') throw Error('TIME_EXPIRED')
        }
        const catalog=reads===1?updated:next
        return {...review,state:'REVIEW',catalog,catalogVersion:catalog.version}
      }
      assert.equal(data.catalogVersion,reads===1?updated.version:next.version)
      if (phase==='service.reserve') {
        if (reads===1 || mode==='racedAgain') return {state:'RETRY'}
        if (mode==='denied') return {state:'DENIED'}
        if (mode==='uncertain') throw Error('lost receipt')
        claims++
        return {state:'RESERVED',claim:'only'}
      }
      finishes++
      assert.equal(data.claim,'only')
      return {state:mode==='paid'?'RETRY':'CURRENT'}
    },reserve=>async req=>{
      assert.equal(treeOf(req).version,reads===1?updated.version:next.version)
      if (!await reserve('gemini-test',20000)) throw Error('MODEL_BUDGET')
      calls++
      return envelope(single('SAME',choice))
    })
    if(mode==='session') await assert.rejects(run,/SESSION_EXPIRED/)
    else if(mode==='edited') await assert.rejects(run,/STALE/)
    else if(mode==='expired') await assert.rejects(run,/TIME_EXPIRED/)
    else if(mode==='uncertain') await assert.rejects(run,/lost receipt/)
    else assert.equal(await run,mode==='denied'?'FAILED':mode==='racedAgain'||mode==='paid'?'RETRY':'CURRENT')
    assert.equal(reads,2)
    assert.deepEqual(phases.slice(0,3),['service.read','service.reserve','service.read'])
    assert.equal(calls,mode==='success'||mode==='paid'?1:0)
    assert.equal(claims,calls)
    assert.equal(finishes,calls)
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

test('an explicit revisit of the same leaf under a new intermediate service keeps only declared modes',async()=>{
  const worker={role:'WORKER' as const,businessEnabled:true}
  const branch=catalogRef(seedCatalog.nodes.find(x=>x.id===dance.parentId)!)
  const initial=await respond({...job,services:[{ref:branch,path:[{label:newDance.label}],modes:['ON_SITE'],capacity:'BUSINESS'}]},worker)
  const before=structuredClone(initial.facts)
  const input={...worker,facts:initial.facts,catalog:updated,text:'Radim i u Beogradu.'}
  const edit={replaceIndex:0,ref:choice,path:[],capacity:null}
  for (const modes of [[],['ON_SITE']]) for (const status of ['ASK','READY']) {
    const {facts}=await respond({status,services:[{...edit,modes}],places:['Vojvodina','Beograd']},input)
    assert.deepEqual(facts.services,[{id:newDance.id,label:newDance.label,modes:['ON_SITE'],capacity:'BUSINESS'}])
  }
  const changed=await respond({status:'READY',services:[{...edit,modes:[],capacity:'PRIVATE'}]},input)
  assert.equal(changed.facts.services[0]?.capacity,'PRIVATE')
  const dual={...updated,nodes:[...seedCatalog.nodes,{...newDance,modes:dance.modes}]}
  const added=await respond({services:[{...edit,modes:['REMOTE','ON_SITE']}]},{...input,catalog:dual})
  assert.deepEqual(added.facts.services.map(s=>[s.id,s.modes,s.capacity]),[
    [newDance.id,['ON_SITE'],'BUSINESS'],[newDance.id,['REMOTE'],undefined],
  ])
  const blocked={...input,facts:{...input.facts,excludedServiceIds:[dance.id]}}
  await assert.rejects(respond({status:'READY',services:[{...edit,modes:[]}]},blocked),/INCOMPLETE_FIELDS/)
  await assert.rejects(respond({status:'READY',services:[{...edit,modes:['ON_SITE']}]},
    {...input,businessEnabled:false}),/INCOMPLETE_FIELDS/)
  assert.deepEqual(initial.facts,before)
})

test('revisiting is not a transfer to a sibling, another branch or an alias and cannot guess the ID',async()=>{
  const service:ServicePlan={...plan(newDance.label),parentId:dance.parentId!,capacity:'BUSINESS'}
  const worker={role:'WORKER' as const,businessEnabled:true,facts:{services:[service]},catalog:updated}
  const edit={replaceIndex:0,ref:choice,modes:[],path:[],capacity:null}
  const untouched=await respond({places:['Srbija']},worker)
  assert.equal(untouched.facts.services[0]?.id,null)
  const otherParent=seedCatalog.nodes.find(n=>n.label==='Časovi matematike')!
  const alias={...newDance,label:'Latino ples',aliases:[newDance.label]}
  for (const node of [dance,{...newDance,parentId:otherParent.id},alias]) {
    const catalog=node===dance ? updated : {...updated,nodes:[...seedCatalog.nodes,node]}
    const {facts}=await respond({services:[{...edit,ref:catalogRef(node)}]},{...worker,catalog})
    assert.equal(facts.services[0]?.id,node.id)
    assert.deepEqual(facts.services[0]?.modes,[])
    assert.equal(facts.services[0]?.capacity,undefined)
  }
  await assert.rejects(respond({services:[{...edit,ref:newDance.id+'|'+dance.label}]},worker),/INVALID_MODEL_RESPONSE/)
})

test('a repeated remote workshop ref preserves the prior handoff only for that service',async()=>{
  const service={ref:ref('Popravka odeće'),modes:['REMOTE'],path:[]}
  const initial=await respond({...task,services:[{...service,handoff:{ship:true,exchangeCity:'Novi Sad'}}],places:[]})
  const input={facts:initial.facts,text:'Želim ponude.'}
  const old=structuredClone(initial.facts.services)
  for (const current of [service,{modes:['REMOTE']},{...service,handoff:null}]) {
    const {facts}=await respond({status:'READY',payment:{mode:'OFFERS'},services:[current]},input)
    assert.deepEqual(facts.services,old)
  }
  const change=await respond({services:[{...service,handoff:{ship:false,exchangeCity:'Niš'}}]},input)
  assert.deepEqual(change.facts.services[0]?.handoff,{required:true,localExchange:{city:'Niš',countryCode:'RS'}})
  for (const other of [{...service,handoff:{ship:false,exchangeCity:null}},{...service,modes:['ON_SITE']},{...service,ref:ref('Krojačke usluge')}]) {
    const {facts}=await respond({services:[other]},input)
    assert.equal(facts.services[0]?.handoff,undefined)
  }
  assert.deepEqual(initial.facts.services,old)
})

test('revisited workshop declarations follow the original mode even when the edits arrive in reverse order',async()=>{
  const parent=seedCatalog.nodes.find(n=>n.label==='Krojačke usluge')!
  const leaf:CatalogNode={...parent,id:'6ca08c5f-bfa6-4058-a643-0a64a3697b16',label:'Krpanje farmerki',parentId:parent.id,aliases:[]}
  const branch={ref:catalogRef(seedCatalog.nodes.find(n=>n.id===parent.parentId)!),path:[{label:leaf.label}]}
  const catalog={version:seedCatalog.version+1,nodes:[...seedCatalog.nodes,leaf]}
  const selection={ref:catalogRef(leaf),path:[]}
  const worker={role:'WORKER' as const,businessEnabled:true}
  const initial=await respond({...job,services:[
    {...branch,modes:['ON_SITE'],capacity:'PRIVATE'},
    {...branch,modes:['REMOTE'],capacity:'BUSINESS',handoff:{ship:false,exchangeCity:'Novi Sad'}},
  ]},worker)
  const input={...worker,catalog,facts:initial.facts}
  for (const swap of [false,true]) {
    const {facts}=await respond({status:'READY',services:[
      {...selection,replaceIndex:1,modes:swap?['ON_SITE']:[],capacity:null},
      {...selection,replaceIndex:0,modes:swap?['REMOTE']:[],capacity:null},
    ]},input)
    const expected=[
      {id:leaf.id,label:leaf.label,modes:['ON_SITE'],capacity:'PRIVATE'},
      {id:leaf.id,label:leaf.label,modes:['REMOTE'],capacity:'BUSINESS',handoff:initial.facts.services[1]!.handoff},
    ]
    assert.deepEqual(facts.services,swap?expected.reverse():expected)
  }
  const need=await respond({...task,services:[{...branch,modes:['REMOTE'],handoff:{ship:false,exchangeCity:'Novi Sad'}}],places:[]})
  const saved=await respond({status:'READY',services:[{...selection,modes:['REMOTE']}]},{catalog,facts:need.facts})
  assert.equal(saved.facts.services[0]?.id,leaf.id)
  assert.deepEqual(saved.facts.services[0]?.handoff,need.facts.services[0]?.handoff)
})

test('a known model failure on a refresh leaves a usable draft, an uncertain receipt still requires a check',async()=>{
  for (const failAt of ['disabled','count','denied','model','reserveReceipt','finishReceipt'] as const) {
    const phases:string[]=[]
    const issues:string[]=[]
    let generations=0
    const result=refreshServices(new InterviewCatalog(),async (phase,data)=>{
      phases.push(phase)
      if (phase==='service.read') return {...review,state:'REVIEW',catalog:updated,catalogVersion:live.version}
      if (phase==='service.reserve') {
        if (failAt==='reserveReceipt') throw Error('connection lost')
        return failAt==='denied'?{state:'DENIED'}:{state:'RESERVED',claim:'reserved'}
      }
      assert.equal(data.state,'FAILED')
      assert.equal(data.claim,'reserved')
      if (failAt==='finishReceipt') throw Error('connection lost')
      return {state:'FAILED'}
    },reserve=>failAt==='disabled'?undefined:async()=>{
      if (failAt==='count') throw Error('MODEL_UNAVAILABLE')
      if (!await reserve('gemini-test',21000)) throw Error('MODEL_BUDGET')
      generations++
      throw Error('MODEL_UNAVAILABLE')
    },issue=>issues.push(issue))
    if (failAt==='reserveReceipt'||failAt==='finishReceipt') {
      await assert.rejects(result,/connection lost/)
      assert.deepEqual(issues,[])
    } else {
      assert.equal(await result,'FAILED')
      assert.deepEqual(issues,['model'])
    }
    const started=failAt==='model'||failAt==='finishReceipt'
    assert.equal(generations,Number(started))
    const asked=failAt!=='disabled' && failAt!=='count'
    assert.deepEqual(phases,['service.read',...(asked?['service.reserve']:[]),...(started?['service.finish']:[])])
  }
})
