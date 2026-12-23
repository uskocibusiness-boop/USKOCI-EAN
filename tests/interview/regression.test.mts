import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {base,envelope,job,ref,respond,task} from './dialogue.mts'

test('invalid price, duration or crew can never become a ready task through a model receipt',async()=>{
  for(const patch of [
    {people:0},{people:51},{people:2.5},{people:'1'},{duration:{minutes:0}},{duration:{minutes:2**31}},
    {payment:{...task.payment,minor:0}}, {payment:{...task.payment,minor:100000000000}},
    {payment:{...task.payment,minor:1},people:2},{payment:{mode:'MY_PRICE',currency:'RSD',minor:2000}},
    {payment:{mode:'MY_PRICE',currency:'RSD',basis:'PER_PERSON'}},{payment:{mode:'OFFERS',minor:2000}},
    {payment:{...task.payment,basis:'HOURLY'}},{payment:{...task.payment,currency:'EUR'}},
    {payment:{mode:'MY_PRICE',minor:10000,basis:'TOTAL'}}, {payment:{mode:'OFFERS',currency:'RSD'}},
    {time:{kind:'FIXED_WINDOW',from:'2027-01-02T14:00',until:'2027-01-02T15:15'},duration:{minutes:76}},
  ]) await assert.rejects(respond({...task,...patch},{text:'Potrebno je 76 minuta za krečenje.'}),JSON.stringify(patch).slice(0,100))
})

test('a budget in another denomination waits for Gemini to ask, then accepts a local offer or quotes',async()=>{
  const saved=(await respond(task)).facts
  const reply='Koliki biste iznos izdvojili u dinarima ili biste radije da dobijete ponude?'
  const turn=await respond({reply,missing:['payment'],clear:['price'],payment:null},{facts:saved,text:'Ispravka, dajem 100 evra.'})
  assert.equal(turn.reply,reply)
  assert.equal(turn.status,'ASK')
  assert.equal(turn.facts.price,undefined)
  assert.equal(turn.facts.priceMode,undefined)
  const facts=turn.facts
  const local=await respond({status:'READY',payment:{...task.payment,minor:1200000}},{facts,text:'Dvanaest hiljada dinara ukupno.'})
  assert.deepEqual(local.facts.price,{minor:1200000,currency:'RSD'})
  const quotes=await respond({status:'READY',payment:{mode:'OFFERS'}},{facts,text:'Ipak želim ponude.'})
  assert.equal(quotes.facts.priceMode,'OFFERS')
  assert.equal(quotes.facts.price,undefined)
})

test('hourly, total, per-person and offers remain distinct, including the allowed maximum',async()=>{
  for (const basis of ['TOTAL','PER_PERSON','HOURLY']) {
    const {facts}=await respond({...task,payment:{mode:'MY_PRICE',currency:'RSD',minor:99999999999,basis},people:50,duration:{minutes:40}},{text:'Za ovaj posao treba 40 minuta.'})
    assert.equal(facts.priceBasis,basis)
    assert.equal(facts.price?.minor,99999999999)
    assert.equal(facts.durationMinutes,40)
  }
  const {facts}=await respond({...task,payment:{mode:'OFFERS'}})
  assert.equal(facts.priceMode,'OFFERS')
  assert.equal(facts.price,undefined)
})

test('the model may ask an honest question while waiting for mode, amount, city or capacity',async()=>{
  const {facts}=await respond({services:[{ref:ref('Krečenje zidova'),modes:[]}],payment:{mode:'MY_PRICE'},missing:['mode','price']})
  assert.equal(facts.services[0]?.modes.length,0)
  assert.equal(facts.price,undefined)
  assert.equal(facts.locations,undefined)
  const work=await respond({services:[{ref:ref('Molerski radovi'),modes:['ON_SITE']}]},{role:'WORKER'})
  assert.equal(work.facts.services[0]?.capacity,undefined)
  assert.equal(work.facts.areas,undefined)
})

test('an edit to a private draft cannot change role, inject identifiers or create a public place',async()=>{
  for(const patch of [{title:'Bulevar Evrope 48'},{description:'Javite se 0601234567'},{description:'Pišite na office@example.com'}]){
    const draft=await respond({...task,...patch})
    assert.equal(draft.facts.mapRequest,undefined)
    assert.deepEqual(draft.facts.locations,task.places)
  }
  for (const patch of [
    {title:'A'},{title:'t'.repeat(161)},{description:'x'.repeat(4001)},
    {places:['Bulevar Evrope 48']},{places:Array(13).fill('Novi Sad')},{places:[]},{role:'WORKER'},
    {bio:'Novi opis'},{clear:['unknown']},{missing:['time']},{services:[]},{mediaIds:['123']},
    {pin:{latitude:45,longitude:20}},{userId:'bad'},{points:[]},{services:[...task.services,...task.services]},
  ]) await assert.rejects(respond({...task,...patch}),JSON.stringify(patch).slice(0,100))
  const text='Pošaljite mi na test@example.org'
  const privateDraft=await respond({...job,bio:{action:'WRITE',text}},{role:'WORKER'})
  assert.equal(privateDraft.facts.bio,text)
  await assert.rejects(respond({...job,title:'Dodatak'},{role:'WORKER'}))
})

test('an untrusted structured result cannot replace a saved service implicitly or introduce stale IDs',async()=>{
  const {facts}=await respond(task)
  const snapshot=structuredClone(facts)
  await assert.rejects(respond({status:'READY',services:[{ref:1,modes:['ON_SITE']}]},{facts}))
  assert.deepEqual(facts,snapshot)
  const service=facts.services[0]!
  for(const bad of [{...service,id:'missing'},{...service,label:'Gletovanje zidova'}]){
    let invoked=false
    await assert.rejects(runInterview({...base,facts:{services:[bad]}},async()=>{invoked=true;return envelope(task)}))
    assert.equal(invoked,false)
  }
})

test('changing a quote preserves only compatible components of a previous explicit amount',async()=>{
  const old=(await respond({...task,payment:{...task.payment,basis:'HOURLY'},duration:{minutes:120}})).facts
  const change=async(payment:unknown,facts=old)=>respond({status:'READY',payment},{facts})
  const number=(await change({mode:'MY_PRICE',currency:'RSD',minor:900000})).facts
  assert.equal(number.priceBasis,'HOURLY')
  const basis=(await change({mode:'MY_PRICE',currency:'RSD',basis:'TOTAL'},number)).facts
  assert.equal(basis.price?.minor,900000)
  const offers=(await change({mode:'OFFERS'},basis)).facts
  assert.equal(offers.price,undefined)
  await assert.rejects(change({mode:'MY_PRICE',currency:'RSD',basis:'TOTAL'},offers))
  await assert.rejects(change({mode:'MY_PRICE',currency:'EUR',minor:5000}))
})
