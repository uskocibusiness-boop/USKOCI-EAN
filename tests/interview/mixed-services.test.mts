import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, seedCatalog, serviceMatches, type Catalog, type InterviewFacts } from '../../supabase/functions/_shared/interview/index.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import type { Language } from '../../supabase/functions/_shared/region/markets.ts'
import { context, conversation } from './dialogue.mts'

const repair: Record<Language,[string,string]> = {
 'sr-Latn':['Treba mi popravka drona u Nišu sutra, 5000 RSD ukupno.','Nudim popravku drona privatno u Nišu i Leskovcu do 30 km.'],
 'sr-Cyrl':['Треба ми поправка дрона у Нишу сутра, 5000 RSD укупно.','Нудим поправку дрона приватно у Нишу и Лесковцу до 30 км.'],
 bs:['Trebam popravku drona u Sarajevu sutra, 150 KM ukupno.','Nudim popravku drona privatno u Sarajevu i Mostaru, 30 km.'],
 hr:['Trebam popravak drona u Zagrebu sutra, 100 EUR ukupno.','Nudim popravak drona privatno u Zagrebu i Splitu do 30 km.'],
 sl:['Potrebujem popravilo drona v Ljubljani jutri, 100 EUR skupaj.','Ponujam popravilo drona zasebno v Ljubljani in Mariboru do 30 km.'],
 mk:['Ми треба поправка на дрон во Скопје утре, 5000 денари вкупно.','Нудам поправка на дрон приватно во Скопје и Тетово до 30 км.'],
 sq:['Më duhet riparim droni në Tiranë nesër, 5000 ALL gjithsej.','Ofroj riparim droni si individ në Tiranë dhe Durrës deri në 30 km.'],
 en:['I need drone repair in Belgrade tomorrow, 5000 RSD total.','I offer drone repair as an individual in Belgrade and Novi Sad within 30 km.'],
}
const titles: Record<Language,string> = {
  'sr-Latn':'Popravka drona','sr-Cyrl':'Поправка дрона',bs:'Popravka drona',hr:'Popravak drona',
  sl:'Popravilo drona',mk:'Поправка на дрон',sq:'Riparim droni',en:'Drone repair',
}
const accepted = {
  id:'a1300000-0000-4000-8000-000000100001',parentId:'a1300000-0000-4000-8000-000000000188',
  kind:'SERVICE' as const,label:'Popravka dronova',modes:['ON_SITE' as const],discovered:true,
}
const catalogue: Catalog = {version:seedCatalog.version+1,nodes:[...seedCatalog.nodes,accepted]}

test('eight translations of a new service have one stable proposal, then one accepted ID in both directions', async () => {
  for (const language of Object.keys(repair) as Language[]) {
    const [taskText,workText] = repair[language]
    const task = conversation(language,'NEED')
    const profile = conversation(language,'WORKER')
    const job = await task.say(taskText)
    const worker = await profile.say(workText)
    for (const result of [job,worker]) {
      assert.equal(result.status,'READY',language)
      const service = result.facts.services[0]!
      assert.equal(service.id,null)
      assert.equal(service.label,accepted.label)
      assert.equal(service.parentId,accepted.parentId)
      assert.deepEqual(service.path,[{kind:'SERVICE',label:accepted.label}])
      assert.deepEqual(service.modes,['ON_SITE'])
    }
    assert.equal(job.facts.title,titles[language])
    assert.equal(worker.facts.services[0]!.capacity,'PRIVATE')
    assert.equal(worker.facts.areas?.length,2)
    assert.equal(worker.facts.radiusKm,30)
    const rebound = await task.say(taskText,catalogue)
    const direct = await conversation(language,'WORKER').say(workText,catalogue)
    assert.equal(rebound.facts.services[0]!.id,accepted.id)
    assert.equal(direct.facts.services[0]!.id,accepted.id)
    assert.ok(serviceMatches(catalogue,rebound.facts.services[0]!.id!,direct.facts.services[0]!.id!,'ON_SITE'))
    assert.equal(task.calls()+profile.calls(),0)
  }
  const distinct = await conversation('sr-Latn','WORKER').say('Servis dronova privatno u Nišu do 15 km.',catalogue)
  assert.equal(distinct.facts.services[0]?.id,null)
  assert.equal(distinct.facts.services[0]?.label,'Servis dronova')
})

test('known and new offers retain independent modes, areas and legal declarations in several languages', async () => {
  const cases: [Language,string][] = [
    ['sr-Latn','Nudim popravku dronova na terenu privatno u Nišu i Leskovcu do 25 km i izradu veb sajtova na daljinu poslovno.'],
    ['sr-Cyrl','Нудим поправку дронова приватно у Нишу и Лесковцу до 25 км и израду веб сајтова на даљину пословно.'],
    ['sq','Ofroj riparim droni si individ në Tiranë dhe Durrës deri në 25 km dhe krijim faqeje interneti online si biznes.'],
    ['en','I offer drone repair on site in Belgrade and Novi Sad within 25 km as an individual and website development remotely as a business.'],
  ]
  for (const [language,words] of cases) {
    const {say,calls} = conversation(language,'WORKER')
    const result = await say(words)
    assert.equal(result.status,'READY',language)
    assert.equal(result.facts.radiusKm,25)
    assert.equal(result.facts.areas?.length,2,language)
    assert.deepEqual(result.facts.services.map(s => [s.label,s.modes,s.capacity]),[
      ['Popravka dronova',['ON_SITE'],'PRIVATE'],['Izrada veb-sajtova',['REMOTE'],'BUSINESS'],
    ],language)
    if (language === 'en' || language === 'sr-Latn') {
      const result = await say(language === 'en' ? 'Remove drone repair.' : 'Ukloni popravku drona.',catalogue)
      assert.equal(result.status,'READY')
      assert.equal(result.facts.services.length,1)
      assert.equal(result.facts.services[0]!.label,'Izrada veb-sajtova')
      assert.equal(result.facts.areas,undefined)
      assert.equal(result.facts.radiusKm,undefined)
    }
    assert.equal(calls(),0)
  }
})

test('a job requires one service while a worker can offer two in either order', async () => {
  for (const pair of ['servis dronova i krečenje zidova','krečenje zidova i servis dronova','servis dronova i popravku mikroskopa']) {
    const w = conversation('sr-Latn','WORKER')
    const offer = await w.say('Nudim '+pair+' privatno u Nišu do 25 km.')
    assert.equal(offer.status,'READY',pair)
    assert.equal(offer.facts.services.length,2)
    assert.ok(offer.facts.services.some(s=>s.label==='Servis dronova'))
    const n = conversation('sr-Latn','NEED')
    const request = await n.say('Treba mi '+pair+' u Nišu sutra, 5000 din.')
    assert.equal(request.missing[0],'single')
    assert.equal(request.facts.services.length,0)
    const chosen = await n.say('Samo servis dronova.')
    assert.equal(chosen.status,'READY')
    assert.equal(chosen.facts.services[0]?.label,'Servis dronova')
    assert.equal(chosen.facts.price?.minor,500000)
    assert.equal(w.calls()+n.calls(),0)
  }
})

test('an area question cannot turn a service edit or shipping country into a city', async () => {
  const {say,calls} = conversation('sr-Latn','WORKER')
  assert.equal((await say('Nudim servis dronova privatno na terenu.')).missing[0],'areas')
  const another = await say('Dodaj i krečenje zidova.')
  assert.equal(another.facts.areas,undefined)
  assert.equal(another.facts.services.length,2)
  await say('Privatno obe.')
  await say('Niš i Novi Sad, do 25 km.')
  assert.deepEqual((await say('Ipak u Zrenjaninu i u Pančevu.')).facts.areas,['Zrenjanin','Pančevo'])
  assert.deepEqual((await say('Beograd umesto Pančeva.')).facts.areas,['Zrenjanin','Beograd'])
  assert.deepEqual((await say('Izbaci Zrenjanin.')).facts.areas,['Beograd'])
  const shipping = await say('Dodaj popravku drona online uz slanje poštom za Srbiju poslovno.')
  assert.deepEqual(shipping.facts.areas,['Beograd'])
  assert.deepEqual(shipping.facts.services.at(-1)?.handoff?.shippingCountries,['RS'])
  const audio = await say('Dodaj poslovno obradu zvučnih zapisa na daljinu.')
  assert.equal(audio.status,'READY')
  assert.deepEqual(audio.facts.areas,['Beograd'])
  assert.equal(audio.facts.services.at(-1)?.label,'Obrada zvučnih zapisa')
  assert.deepEqual(audio.facts.services.at(-1)?.modes,['REMOTE'])
  assert.equal(audio.facts.services.at(-1)?.handoff,undefined)
  assert.equal(calls(),0)
})

test('meeting for pickup preserves remote work, other service locations and a dual-mode offer', async () => {
  const task = conversation('sr-Latn','NEED')
  const worker = conversation('sr-Latn','WORKER')
  const both = conversation('sr-Latn','WORKER')
  const order = await task.say('Treba mi popravka drona na daljinu, sutra, 5000 RSD ukupno.')
  assert.equal(order.missing[0],'handoffNeed')
  const filming = await worker.say('Nudim snimanje dronom privatno u Beogradu do 30 km.')
  assert.equal(filming.facts.services[0]?.parentId?.slice(-3),'234')
  await worker.say('Dodaj popravku drona privatno na daljinu.')
  for (const dialog of [task,worker]) {
    const exchange = await dialog.say('Lično preuzimanje u Novom Sadu.')
    assert.equal(exchange.status,'READY')
    assert.deepEqual(exchange.facts.services.at(-1)?.modes,['REMOTE'])
    assert.deepEqual(exchange.facts.services.at(-1)?.handoff?.localExchange,{countryCode:'RS',city:'Novi Sad'})
    assert.equal(exchange.facts.locations,undefined)
    if (dialog===worker) {
      assert.deepEqual(exchange.facts.areas,['Beograd'])
      assert.equal(exchange.facts.radiusKm,30)
      assert.deepEqual(exchange.facts.services[0],filming.facts.services[0])
    }
  }
  await both.say('Nudim popravku dronova i na terenu i na daljinu, privatno u Beogradu, 25 km.')
  const shipment = await both.say('Šaljem poštom za Srbiju.')
  assert.deepEqual(shipment.facts.services[0]?.modes,['ON_SITE','REMOTE'])
  assert.deepEqual(shipment.facts.services[0]?.handoff?.shippingCountries,['RS'])
  assert.deepEqual(shipment.facts.areas,['Beograd'])
  assert.equal(task.calls()+worker.calls()+both.calls(),0)
})

test('editing a file and digitising a tape require different handoff questions', async () => {
  const {say,calls} = conversation('sr-Latn','WORKER')
  const digital = await say('Nudim montažu snimaka sa drona privatno na daljinu.')
  assert.equal(digital.status,'READY')
  const physical = await say('Dodaj digitalizaciju starih VHS kaseta na daljinu, privatno.')
  assert.equal(physical.missing[0],'handoffNeed')
  assert.equal((await say('Šaljem poštom.')).missing[0],'handoff')
  const done = await say('Srbija.')
  assert.equal(done.status,'READY')
  assert.deepEqual(done.facts.services[0],digital.facts.services[0])
  assert.deepEqual(done.facts.services[1]?.handoff?.shippingCountries,['RS'])
  assert.equal(calls(),0)
})

test('the noun after a clarification can complete the same offer without a repeated question', async () => {
  const {say,calls} = conversation('sr-Latn','WORKER')
  const start = await say('Popravljam dronove privatno u Nišu i Beogradu, do 25 km.')
  assert.equal(start.missing[0],'specify')
  const help = await say('Ne znam naziv.')
  assert.equal(help.missing[0],'specify')
  assert.notEqual(help.reply,start.reply)
  assert.deepEqual(help.facts,start.facts)
  const proposal = await say('Servis dronova.')
  assert.equal(proposal.status,'READY')
  assert.deepEqual(proposal.facts.areas,['Niš','Beograd'])
  assert.deepEqual(proposal.facts.services[0]?.modes,['ON_SITE'])
  assert.equal(proposal.facts.services[0]?.capacity,'PRIVATE')
  assert.equal(calls(),1)
  // The absence of a catalogue ID is not evidence of a repeated answer.
  const unclear = await say('Nešto mi je promaklo.')
  assert.equal(unclear.status,'ASK')
  assert.deepEqual(unclear.facts,proposal.facts)
  const different = conversation('sr-Latn','WORKER')
  await different.say('Popravljam dronove privatno u Nišu, do 25 km.')
  const other = await different.say('Krečenje zidova.')
  assert.ok(other.missing.includes('capacity'))
  assert.equal(other.facts.services[0]?.capacity,undefined)
})

test('a reply to a naming question is not itself evidence of a marketable service', async () => {
  const opening = 'Imam jedan zadatak u Nišu sutra, 5000 dinara ukupno.'
  const vague: Record<Language,string> = {
    'sr-Latn':'Nisam siguran.', 'sr-Cyrl':'Не знам.',bs:'Hvala lijepo.',hr:'Ne znam naziv.',
    sl:'Ne vem.',mk:'Не сум сигурен.',sq:'Nuk e di.',en:'Not sure.',
  }
  for (const language of Object.keys(vague) as Language[]) {
    const base = context(language,'NEED')
    const text = repair[language][0]
    const before = await runInterview({...base,text:vague[language]})
    assert.equal(before.missing[0],'specify')
    const history = [{role:'assistant' as const,text:before.reply}]
    const clarify = await runInterview({...base,text:vague[language],facts:before.facts,history},
      async()=>assert.fail('an acknowledgement has no work to extract'))
    assert.equal(clarify.source,'LOCAL')
    assert.notEqual(clarify.reply,before.reply)
    assert.equal(clarify.status,'ASK')
    assert.deepEqual(clarify.facts.services,[])
    const actual = await runInterview({...base,text,facts:clarify.facts,history:[{role:'assistant',text:clarify.reply}]})
    assert.equal(actual.status,'READY',language)
    assert.equal(actual.facts.services[0]?.label,accepted.label)
  }
  for (const unclear of ['Kako god.', 'Bilo šta.', 'Po dogovoru.', 'To je sve.', 'Pitanje je nejasno.',
    'Nešto oko računara.', 'Treba mi neko pouzdan.', 'Any kind of work.', 'Whatever is needed.', 'Thank you.']) {
    const {say} = conversation('sr-Latn','NEED')
    const initial = await say(opening)
    const answer = await say(unclear)
    assert.equal(answer.status,'ASK',unclear)
    assert.deepEqual(answer.facts.services,[],unclear)
    assert.deepEqual(answer.facts.price,initial.facts.price)
    assert.deepEqual(answer.facts.locations,initial.facts.locations)
    const done = await say('Popravka teleskopa.')
    assert.equal(done.status,'READY')
    assert.equal(done.facts.services[0]?.label,'Popravka teleskopa')
  }
})

test('a focused long profile keeps relevant candidates, the latest correction and no duplicated current turn', async () => {
  const services = seedCatalog.nodes.filter(row => row.kind === 'SERVICE' && row.label !== 'Dizajn logotipa')
    .slice(0,45).map(row => ({id:row.id,label:row.label,modes:row.modes,capacity:'PRIVATE' as const}))
  const facts: InterviewFacts = {services}
  const text = 'Ipak bih da nudim dizajn logotipa.'
  const {request} = modelRequest({...context('sr-Latn','WORKER'),text,facts,focus:{field:'service',serviceIndex:2},
    history:[{role:'user',text:'U početku ' + 'opis '.repeat(90) + 'ispravka na kraju.'},
      {role:'user',text},{role:'user',text:'kontakt@example.invalid'}]},facts,['specify'])
  const data = JSON.parse(request.contents[0]!.parts[0]!.text)
  assert.ok(data.catalogue.length<=20)
  assert.ok(data.catalogue.some((row:unknown[])=>row[2]==='Dizajn logotipa'))
  assert.equal(data.known.serviceCount,45)
  assert.equal(data.known.services.length,8)
  assert.equal(data.known.services[0].label,services[2]!.label)
  assert.equal(data.history.length,1)
  assert.match(data.history[0].text,/ispravka na kraju/)
  assert.ok(data.history[0].text.length<=220)
  assert.doesNotMatch(JSON.stringify(request),/kontakt@|a1300000/)
})

test('a model may not embed a place, role or work mode in a global service label', async () => {
  for (const newName of ['Servis dronova u Nišu','Servis dronova si individ','Servis dronova preko interneta']) {
    const result = await runInterview({...context('sr-Latn','WORKER'),text:'Mogu da popravljam dronove privatno u Nišu, 25 km.'},
      async()=>({candidates:[{finishReason:'STOP',content:{parts:[{text:JSON.stringify({
        decision:'ALLOW',services:[{action:'INCLUDE',newName,quote:'popravljam dronove'}],
      })}]}}]}))
    assert.equal(result.status,'ASK',newName)
    assert.equal(result.facts.services.length,0)
  }
})
