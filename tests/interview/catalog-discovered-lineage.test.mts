import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type CatalogNode,type InterviewFacts,type Mode,type ServicePlan} from '../../supabase/functions/_shared/interview/index.ts'
import {availableModes,indexCatalog,validateServicePlans} from '../../supabase/functions/_shared/interview/catalog.ts'
import {serviceFromModel} from '../../supabase/functions/_shared/interview/services.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {reviewRequest} from '../../supabase/functions/_shared/interview/service-review.ts'
import {base,contextOf,envelope,treeOf} from './dialogue.mts'
import {assertSchema} from './schema.mts'
import {seedCatalog} from './seed.mts'

const find=(name:string)=>seedCatalog.nodes.find(node=>node.label===name)!
const child=(label:string,parent:CatalogNode,first:Mode='ON_SITE'):CatalogNode=>({
  id:'test-'+label,parentId:parent.id,kind:'SERVICE',label,modes:[first],discovered:true,
})
const course=child('Obuka iz modelovanja',find('Digitalne veštine'))
const advanced=child('Obuka iz parametarskog modelovanja',course)
const topic='Obuka iz modelovanja kućišta'
const catalog={version:7,nodes:[...seedCatalog.nodes,course,advanced]}
const index=indexCatalog(catalog)

test('an on-site specialty and its remote counterpart work in either order, even on the next turn',async()=>{
  const row=(...modes:Mode[])=>({newLevels:[topic],ref:course.label,modes,capacity:'PRIVATE'})
  const local=row('ON_SITE'),remote=row('REMOTE')
  const offer=async(services:object[],facts?:InterviewFacts)=>{
    const input={...base,role:'WORKER' as const,catalog,facts,text:facts?'Dodajte i nastavu na daljinu.':
      'Privatno držim obuku iz modelovanja kućišta u Subotici.'+(services.length>1?' Može i na daljinu.':'')}
    let calls=0
    const result=await runInterview(input,async request=>{
      calls++
      const answer={intent:'OFFER',status:'READY',reply:'Pregledajte usluge.',profile:{
        services,...(!facts&&{places:['Subotica']}),
      }}
      assertSchema(request.generationConfig.responseJsonSchema,answer)
      return envelope(answer)
    })
    assert.equal(calls,1)
    assert.equal(result.status,'READY')
    validateServicePlans(index,result.facts.services)
    return result.facts
  }
  const saved=await offer([local])
  const later=await offer([{...remote,replaceIndex:null}],saved)
  const forward=await offer([local,remote])
  const reverse=await offer([remote,local])
  assert.deepEqual(later.services,forward.services)
  assert.deepEqual(reverse.services,forward.services.slice().reverse())
  assert.deepEqual(later.services.map(x=>[x.parentId,x.label,x.modes,x.capacity]),[
    [course.id,topic,['ON_SITE'],'PRIVATE'],[course.id,topic,['REMOTE'],'PRIVATE'],
  ])
  const reopened=contextOf(modelRequest({...base,catalog,role:'WORKER',facts:later}).request).known
  assert.deepEqual(reopened.services.map((x:{modes:Mode[]})=>x.modes),[['ON_SITE'],['REMOTE']])
  assert.throws(()=>validateServicePlans(index,[...later.services,later.services[0]!]),/DUPLICATE_SERVICE/)
  assert.deepEqual(saved.services.map(s=>s.modes),[['ON_SITE']])
  assert.deepEqual(course.modes,['ON_SITE'])
})

test('catalogue, both decisions and review agree on effective modes through discovered levels',()=>{
  const next={id:null,parentId:advanced.id,label:topic,modes:['REMOTE'],path:[{kind:'SERVICE',label:topic}]} satisfies ServicePlan
  const before=structuredClone(catalog)
  assert.deepEqual(availableModes(index,advanced),['ON_SITE','REMOTE'])
  for(const role of ['NEED','WORKER'] as const){
    const input={...base,catalog,role}
    const tree=treeOf(modelRequest(input).request)
    assert.deepEqual(tree.rows.find(([name])=>name===advanced.label),[advanced.label,course.label,'OR'])
    assert.deepEqual(treeOf(reviewRequest(index,{role,pending:[0],services:[next]})),tree)
    const select=(path:object[])=>serviceFromModel(index,input,{ref:advanced.label,path,modes:['REMOTE']})
    const direct=select([])
    assert.equal(direct.id,advanced.id)
    assert.deepEqual(select([{label:topic}]),next)
    validateServicePlans(index,[direct,next])
  }
  assert.deepEqual(catalog,before)
})

test('a fixed service stops inheritance and physical handoff remains mandatory',()=>{
  const blocked=child('Priprema specijalnog premaza',find('Molerski radovi'))
  const below=child('Priprema ilovače',blocked)
  const workshop={...child('Obrada šablona',course),exchange:true}
  const current=indexCatalog({version:8,nodes:[...catalog.nodes,blocked,below,workshop]})
  const proposal=(parent:CatalogNode):ServicePlan=>({
    id:null,parentId:parent.id,label:'Nova specijalnost',path:[{kind:'SERVICE',label:'Nova specijalnost'}],modes:['REMOTE'],
  })
  assert.deepEqual(availableModes(current,below),['ON_SITE'])
  assert.throws(()=>validateServicePlans(current,[proposal(below)]),/INVALID_BRANCH_MODES/)
  assert.throws(()=>validateServicePlans(current,[proposal(workshop)]),/HANDOFF_REQUIRED/)
  validateServicePlans(current,[{...proposal(workshop),handoff:{required:true,shippingCountries:['RS']}}])
})
