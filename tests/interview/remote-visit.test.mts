import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type GeminiTransport, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { base, contextOf, envelope, ref } from './dialogue.mts'
import { checkedDecision, replayDecision } from './schema.mts'
import { finalCopy } from '../../supabase/functions/_shared/interview/response.ts'
import { serviceFromModel } from '../../supabase/functions/_shared/interview/services.ts'
import { indexCatalog } from '../../supabase/functions/_shared/interview/catalog.ts'

// Provider and geocoder fixtures exercise the wire contract and actual draft
// merge. They cannot establish which mode the live model will choose.
const city='Novi Sad'
const landmark='Futoška pijaca'
const remote={modes:['REMOTE']}
const visit={modes:['ON_SITE']}
const item={ref:ref('Pranje tepiha'),newLevels:[],...remote}
const request={...base,requestId:'wash',locationAllowed:true,
  text:'Sam ostavljam jedan tepih dva puta tri u radionici u Novom Sadu. Očekujem ponude i fleksibilan sam.'}
const ready={intent:'REQUEST',status:'READY',reply:'Možete pregledati detalje.'}
const details={title:'Pranje tepiha',description:'Treba mi pranje tepiha dimenzija 2 × 3 m.',
  people:1,payment:{mode:'OFFERS'},time:{kind:'FLEXIBLE'}}
const exchange={...ready,...details,services:[{...item,handoff:{ship:false,exchangeCity:city}}]}
test('omitting handoff keeps it unchanged, but an invalid replacement cannot silently change one option',()=>{
  const catalog=indexCatalog(request.catalog!)
  const input={ref:item.ref,...remote}
  assert.equal(serviceFromModel(catalog,request,input).handoff,undefined)
  assert.equal(serviceFromModel(catalog,request,{...input,handoff:{ship:false}}).handoff,undefined)
  for(const handoff of [{ship:null},{exchangeCity:city},{ship:true,exchangeCity:city,other:true},null]) {
    assert.throws(()=>serviceFromModel(catalog,request,{...input,handoff}),{section:'handoff'})
  }
})

const action={action:'SEARCH',next:'READY',stops:[{city,lookup:{phrase:landmark}}]}
const pickup={intent:'REQUEST',status:'ASK',services:[visit],reply:action,title:details.title,
  description:'Treba mi pranje tepiha dimenzija 2 × 3 m, uz preuzimanje i vraćanje uveče.'}
const point={city,latitude:45,longitude:20,privateLabel:'Privatna lokacija',area:'Centar',resolutionId:'r',placeId:'p'}
const provider=(proposal:object):GeminiTransport=>async request=>
  envelope(replayDecision(request.generationConfig.responseJsonSchema,proposal))
const noSearch=async()=>assert.fail('no geocoder call for a handoff or an unconfirmed mode')
const original=()=>runInterview(request,provider(exchange),undefined,noSearch)

test('legacy workshop drop-off and shipping remain readable without a map',async()=>{
  const first=await original()
  assert.equal(first.status,'READY')
  assert.equal(first.facts.locations,undefined)
  assert.equal(first.facts.services[0]?.handoff?.localExchange?.city,city)
  const evolve=async (facts:InterviewInput['facts'],text:string,edit:object)=>
    (await runInterview({...request,text,facts},provider({...ready,services:[{...remote,...edit}]}),undefined,noSearch)).facts
  const both=await evolve(first.facts,'Mogu i da pošaljem.',{handoff:{ship:true,exchangeCity:city}})
  assert.deepEqual(both.services[0]?.handoff,{required:true,localExchange:{city,countryCode:'RS'},shippingCountries:['RS']})
  const mail=await evolve(both,'Ipak samo slanje.',{handoff:{ship:true,exchangeCity:null}})
  assert.deepEqual(mail.services[0]?.handoff,{required:true,shippingCountries:['RS']})
  const personal=await evolve(mail,'Ipak ću samo lično u radionici u Nišu.',{handoff:{exchangeCity:'Niš',ship:false}})
  assert.deepEqual(personal.services[0]?.handoff,{required:true,localExchange:{city:'Niš',countryCode:'RS'}})
  assert.equal(personal.services[0]?.id,first.facts.services[0]?.id)
  assert.equal(personal.locations,undefined)
})

test('a visit replaces an earlier remote handoff only when Gemini explicitly changes the mode',async()=>{
  const {facts}=await original()
  const snapshot=structuredClone(facts)
  const next={...request,facts,requestId:'collect',
    text:'Ipak mi treba da dođu po tepih i da ga vrate uveče. Preuzimanje kod Futoške pijace.'}
  const stale={intent:'REQUEST',status:'ASK',reply:action}
  // The current wire format requires the visit decision. Also reject stale
  // replies supplied by an older provider before a private geocoder call.
  const legacy=async()=>envelope(stale)
  await assert.rejects(runInterview(next,legacy,undefined,noSearch),{section:'remoteMap'})
  const changed={...pickup,reply:{...action,mode:'ON_SITE'}}
  const {services:_,...single}=changed
  await assert.rejects(runInterview(next,provider({...changed,services:[{...item,handoff:{ship:false,exchangeCity:city}}]}),
    undefined,noSearch),{section:'remoteMap'})
  for (const retry of [false,true]) {
    const calls:string[]=[]
    const saved=await runInterview(next,async r=>{
      const known=contextOf(r).known.services
      assert.deepEqual(known[0].modes,['REMOTE'])
      assert.deepEqual(known[0].handoff,{ship:false,exchangeCity:city})
      calls.push('model')
      if (retry) return legacy()
      assert.throws(()=>checkedDecision(r.generationConfig.responseJsonSchema,stale))
      return provider(single)(r)
    },undefined,async query=>{calls.push(query);return point},issue=>{
      assert.equal(issue.section,'remoteMap')
      return async r=>{
        calls.push('repair')
        assert.match(r.systemInstruction.parts.at(-1)!.text,/reply\.mode=ON_SITE.*services izaberite ON_SITE/)
        return provider(changed)(r)
      }
    },undefined,async outcome=>{
      calls.push(outcome.result)
      assert.ok(!JSON.stringify(outcome).includes(landmark))
      return 'Da li je označeno pravo mesto?'
    })
    assert.deepEqual(calls,['model',...(retry?['repair']:[]),landmark+', '+city,'found'])
    assert.deepEqual(saved.facts.services[0]?.modes,['ON_SITE'])
    assert.equal(saved.facts.services[0]?.id,facts.services[0]?.id)
    assert.equal(saved.facts.services[0]?.handoff,undefined)
    assert.deepEqual(saved.facts.mapRequest?.suggestions,[point])
    assert.equal(saved.facts.description,pickup.description)
    assert.equal(saved.facts.priceMode,'OFFERS')
    assert.deepEqual(saved.facts.schedule,facts.schedule)
    assert.equal(saved.reply,'Da li je označeno pravo mesto?')
    assert.deepEqual(facts,snapshot)
    const cancel=await runInterview({...next,facts:saved.facts,text:'Odneću lično u radionicu u Novom Sadu.'},
      provider({...ready,title:details.title,description:details.description,services:[{...remote,handoff:{ship:false,exchangeCity:city}}],clear:['places']}),undefined,noSearch)
    assert.equal(cancel.facts.mapRequest,undefined)
    assert.equal(cancel.facts.locations,undefined)
    assert.equal(cancel.facts.services[0]?.handoff?.localExchange?.city,city)
  }
})

test('a manual visit decision needs no second service row or location lookup',async()=>{
  const originalCopy='Lično ostavljam tepih u servisu. Potrebno je pranje sa obe strane.'
  const {facts}=await runInterview(request,provider({...exchange,description:originalCopy}),undefined,noSearch)
  for (const action of ['DETAIL','PICK']) {
    const question='Koja lokacija Vam odgovara?'
    const change={intent:'REQUEST',status:'ASK',task:null,reply:{
      action,question,mode:'ON_SITE',stops:[{city}],next:'READY',
    }}
    const answer=await runInterview({...request,facts,locationAllowed:false,text:'Ipak mi treba preuzimanje kod mene.'},
      provider(change),undefined,noSearch)
    assert.deepEqual(answer.facts.services[0]?.modes,['ON_SITE'])
    assert.equal(answer.facts.services[0]?.id,facts.services[0]?.id)
    assert.equal(answer.facts.services[0]?.handoff,undefined)
    assert.equal(answer.facts.priceMode,'OFFERS')
    assert.equal(answer.reply,question)
    // A stale drop-off must not reach the preview through a manual point.
    assert.equal(answer.facts.scope,originalCopy)
    assert.equal(answer.facts.description,undefined)
    assert.deepEqual(answer.facts.locations,[city])
    assert.equal(!!answer.facts.awaitingAddress,action==='DETAIL')
    assert.equal(answer.status,'ASK')
    assert.equal(answer.facts.mapNext?.topic,'details')
    const description='Molim za preuzimanje tepiha i pranje sa obe strane.'
    const copy=finalCopy(indexCatalog(request.catalog!),{...request,facts:answer.facts,confirmedPlaces:1},
      {title:details.title,description:[description]})
    assert.deepEqual(copy,{title:details.title,description})
    // A complete new description needs no second composition at confirmation.
    const updated=await runInterview({...request,facts,locationAllowed:false},
      provider({...change,task:{description:[description],title:details.title}}),undefined,noSearch)
    assert.equal(updated.facts.description,description)
    assert.equal(updated.facts.scope,undefined)
    assert.equal(updated.facts.mapNext,undefined)
    const partial={...facts}
    delete partial.schedule
    const ask=await runInterview({...request,facts:partial,locationAllowed:false},
      provider({...change,reply:{...change.reply,next:'time'}}),undefined,noSearch)
    assert.equal(ask.status,'ASK')
    assert.equal(ask.facts.mapNext?.topic,'time')
  }
})

test('a pickup or return can ask for the visit address. Ambiguous work waits without guessing',async()=>{
  const need={...request,text:'Neka dođu po tepih i vrate ga, u Novom Sadu.'}
  const question='Gde treba preuzeti tepih?'
  const detail=await runInterview(need,provider({...details,intent:'REQUEST',status:'ASK',
    services:[{ref:item.ref,newLevels:[],...visit}],reply:{action:'DETAIL',stops:[{city}],question,next:'READY'}}),undefined,noSearch)
  assert.equal(detail.reply,question)
  assert.deepEqual(detail.facts.locations,[city])
  assert.equal(detail.facts.awaitingAddress,true)
  assert.equal(detail.facts.mapRequest,undefined)
  const uncertain=await runInterview({...request,text:'Treba mi pranje tepiha.'},provider({intent:'REQUEST',status:'ASK',
    services:[{ref:item.ref,newLevels:[],modes:[]}],missing:['modes'],reply:'Da li biste doneli tepih ili želite preuzimanje?'}),undefined,noSearch)
  assert.deepEqual(uncertain.facts.services[0]?.modes,[])
  assert.equal(uncertain.status,'ASK')
  assert.equal(uncertain.facts.locations,undefined)
})

test('an incomplete remote task reports handoff instead of an unrelated choice of service',async()=>{
  const requestNoPlace={...request,text:'Imam jedan tepih, još nisam odlučio kako da ga predam.'}
  const result=await runInterview(requestNoPlace,provider({...exchange,services:[item]}),undefined,noSearch,issue=>{
    assert.equal(issue.section,'handoff')
    return provider({...details,intent:'REQUEST',status:'ASK',services:[item],missing:['handoff'],
      reply:'Da li biste tepih predali lično ili poslali?'})
  })
  assert.equal(result.status,'ASK')
  assert.equal(result.facts.services[0]?.label,'Pranje tepiha')
  assert.equal(result.facts.services[0]?.handoff,undefined)
})

test('public exchange uses only canonical locality names, never a precise landmark or an ambiguous place', async()=>{
  for(const exchangeCity of [landmark,'Bulevar Evrope','Bulevar Evrope 42','Bošnjane','Vojvodina'])
    await assert.rejects(runInterview(request,provider({...exchange,services:[{...item,handoff:{ship:false,exchangeCity}}]}),undefined,noSearch),
      {section:'handoff'})
  for (const [exchangeCity,canonical] of [['Нови Сад',city],['Nišu','Niš'],['Subotica','Subotica'],['Bošnjane (Rača)','Bošnjane (Rača)']]) {
    const result=await runInterview(request,provider({...exchange,services:[{...item,handoff:{ship:false,exchangeCity}}]}),undefined,noSearch)
    assert.equal(result.facts.services[0]?.handoff?.localExchange?.city,canonical)
  }
})

test('a map-mode conflict retains the proposed task as a hint without accepting it or replaying a lookup',async()=>{
  const history:InterviewInput['history']=[{role:'user',text:'Dobar dan.'},{role:'assistant',text:'Kako mogu da pomognem?'}]
  const text='Dođite po tepih kod Futoške pijace u Novom Sadu i vratite mi ga. Fleksibilan sam, nudim ukupno 4.200.'
  const payment={mode:'MY_PRICE',minor:420000,currency:'RSD',basis:'TOTAL'}
  const terms={payment,people:1,time:{kind:'FLEXIBLE'}}
  const incomplete={services:[item],...terms}
  const first={intent:'REQUEST',status:'ASK',task:incomplete,reply:action}
  const calls:string[]=[]
  const result=await runInterview({...request,text,history},async req=>{
    calls.push('first')
    return provider(first)(req)
  },undefined,async q=>{calls.push(q);return point},issue=>{
    assert.equal(issue.section,'remoteMap')
    return async (req,withoutChanges)=>{
      calls.push('repair')
      const context=contextOf(req)
      assert.deepEqual(context.history,history)
      assert.equal(context.text,text)
      assert.deepEqual(context.known.services,[])
      assert.deepEqual(context.previousChanges,incomplete)
      assert.equal(context.deliveredQuestion,undefined)
      assert.ok(withoutChanges)
      const minimal=contextOf(withoutChanges())
      assert.deepEqual(minimal.history,history)
      assert.equal(minimal.text,text)
      assert.equal(minimal.previousChanges,undefined)
      return provider({...first,task:{...terms,services:[{ref:item.ref,newLevels:[],...visit}]}})(req)
    }
  },undefined,async()=>{calls.push('map');return 'Da li je označeno pravo mesto?'})
  assert.deepEqual(calls,['first','repair',landmark+', '+city,'map'])
  assert.deepEqual(result.facts.services[0]?.modes,['ON_SITE'])
  assert.equal(result.facts.services[0]?.handoff,undefined)
  assert.deepEqual(result.facts.mapRequest?.suggestions,[point])
  assert.equal(result.facts.price?.minor,payment.minor)
  assert.equal(result.facts.schedule?.kind,'FLEXIBLE')
})
