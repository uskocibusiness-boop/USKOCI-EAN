import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type GeminiTransport, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { base, contextOf, envelope, ref } from './dialogue.mts'
import { checkedDecision } from './schema.mts'

// Provider and geocoder fixtures exercise the wire contract and actual draft
// merge. They cannot establish which mode the live model will choose.
const city='Novi Sad'
const landmark='Futoška pijaca'
const remote={modes:['REMOTE'],path:[]}
const visit={modes:['ON_SITE'],path:[]}
const item={ref:ref('Pranje tepiha'),...remote}
const request={...base,requestId:'wash',locationAllowed:true,
  text:'Sam ostavljam jedan tepih dva puta tri u radionici u Novom Sadu. Očekujem ponude i fleksibilan sam.'}
const ready={intent:'REQUEST',status:'READY',reply:'Možete pregledati detalje.'}
const details={title:'Pranje tepiha',description:'Treba mi pranje tepiha dimenzija 2 × 3 m.',
  people:1,payment:{mode:'OFFERS'},time:{kind:'FLEXIBLE'}}
const exchange={...ready,...details,services:[{...item,exchangeCity:city}]}
const action={action:'SEARCH',next:'READY',stops:[{city,lookup:{phrase:landmark}}]}
const pickup={intent:'REQUEST',status:'ASK',services:[visit],reply:action,
  description:'Treba mi pranje tepiha dimenzija 2 × 3 m, uz preuzimanje i vraćanje uveče.'}
const point={city,latitude:45,longitude:20,privateLabel:'Privatna lokacija',area:'Centar',resolutionId:'r',placeId:'p'}
const provider=(proposal:object):GeminiTransport=>async request=>
  envelope(checkedDecision(request.generationConfig.responseJsonSchema,proposal))
const noSearch=async()=>assert.fail('no geocoder call for a handoff or an unconfirmed mode')
const original=()=>runInterview(request,provider(exchange),undefined,noSearch)

test('independent workshop drop-off and shipping stay on the service, not the map',async()=>{
  const first=await original()
  assert.equal(first.status,'READY')
  assert.equal(first.facts.locations,undefined)
  assert.equal(first.facts.services[0]?.handoff?.localExchange?.city,city)
  const evolve=async (facts:InterviewInput['facts'],text:string,edit:object)=>
    (await runInterview({...request,text,facts},provider({...ready,services:[{...remote,...edit}]}),undefined,noSearch)).facts
  const both=await evolve(first.facts,'Mogu i da pošaljem.',{ship:true})
  assert.deepEqual(both.services[0]?.handoff,{required:true,localExchange:{city,countryCode:'RS'},shippingCountries:['RS']})
  const mail=await evolve(both,'Ipak samo slanje.',{clearExchangeCity:true})
  assert.deepEqual(mail.services[0]?.handoff,{required:true,shippingCountries:['RS']})
  const personal=await evolve(mail,'Ipak ću samo lično u radionici u Nišu.',{exchangeCity:'Niš',ship:false})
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
  await assert.rejects(runInterview(next,provider(stale),undefined,noSearch),{section:'remoteMap'})
  for (const retry of [false,true]) {
    const calls:string[]=[]
    const saved=await runInterview(next,async r=>{
      const known=contextOf(r).known.services
      assert.deepEqual(known[0].modes,['REMOTE'])
      assert.equal(known[0].exchangeCity,city)
      calls.push('model')
      return provider(retry?stale:pickup)(r)
    },undefined,async query=>{calls.push(query);return point},issue=>{
      assert.equal(issue.section,'remoteMap')
      return async r=>{
        calls.push('repair')
        assert.match(r.systemInstruction.parts.map(p=>p.text).join('\n'),/task\.services/)
        return provider(pickup)(r)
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
      provider({...ready,description:details.description,services:[{...remote,exchangeCity:city}],clear:['places']}),undefined,noSearch)
    assert.equal(cancel.facts.mapRequest,undefined)
    assert.equal(cancel.facts.locations,undefined)
    assert.equal(cancel.facts.services[0]?.handoff?.localExchange?.city,city)
  }
})

test('a pickup or return can ask for the visit address. Ambiguous work waits without guessing',async()=>{
  const need={...request,text:'Neka dođu po tepih i vrate ga, u Novom Sadu.'}
  const question='Gde treba preuzeti tepih?'
  const detail=await runInterview(need,provider({...details,intent:'REQUEST',status:'ASK',
    services:[{ref:item.ref,...visit}],reply:{action:'DETAIL',stops:[{city}],question,next:'READY'}}),undefined,noSearch)
  assert.equal(detail.reply,question)
  assert.deepEqual(detail.facts.locations,[city])
  assert.equal(detail.facts.awaitingAddress,true)
  assert.equal(detail.facts.mapRequest,undefined)
  const uncertain=await runInterview({...request,text:'Treba mi pranje tepiha.'},provider({intent:'REQUEST',status:'ASK',
    services:[{ref:item.ref,path:[],modes:[]}],missing:['modes'],reply:'Da li biste doneli tepih ili želite preuzimanje?'}),undefined,noSearch)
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
    await assert.rejects(runInterview(request,provider({...exchange,services:[{...item,exchangeCity}]}),undefined,noSearch),
      {section:'handoff'})
  for (const [exchangeCity,canonical] of [['Нови Сад',city],['Nišu','Niš'],['Subotica','Subotica'],['Bošnjane (Rača)','Bošnjane (Rača)']]) {
    const result=await runInterview(request,provider({...exchange,services:[{...item,exchangeCity}]}),undefined,noSearch)
    assert.equal(result.facts.services[0]?.handoff?.localExchange?.city,canonical)
  }
})
