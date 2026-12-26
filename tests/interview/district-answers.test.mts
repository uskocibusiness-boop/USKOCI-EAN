import assert from 'node:assert/strict'
import test from 'node:test'
import {afterSearch,runInterview,type InterviewFacts,type MapSuggestion} from '../../supabase/functions/_shared/interview/index.ts'
import type {MapDetail} from '../../supabase/functions/_shared/interview/map-dialogue.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {startingPin} from '../../src/interview/geo.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const city='Novi Sad', district='Detelinara', street='Ogledna 16'
const service={ref:ref('Krečenje zidova'),newLevels:[],modes:['ON_SITE']}
const input={...base,locationAllowed:true,mapAck:true,requestId:'a',text:'Na Detelinari u Novom Sadu, Ogledna 16.'}
const stop={city,neighborhood:district,lookup:{phrase:street}}
const reply='Odgovor probnog modela.'
const point={city,area:null,latitude:45.26,longitude:19.82,privateLabel:street,placeId:'gn:3194360',resolutionId:'p'}
const usage={promptTokenCount:350,candidatesTokenCount:25,thoughtsTokenCount:0,totalTokenCount:375}

async function attempt(result:MapSuggestion,options:{
  text?:string, stops?:unknown[], facts?:InterviewFacts, noService?:boolean
}={}) {
  let primary=0,extras=0,guide='',detail:MapDetail|undefined
  const sent:string[]=[]
  const stops=options.stops??[stop]
  const data={...input,...(options.facts&&{requestId:'b',facts:options.facts}),text:options.text??input.text}
  const output=await runInterview(data,async req=>{
    primary++
    const answer={intent:'REQUEST',status:'ASK',reply:{action:'SEARCH',stops,next:options.noService?'service':'time'},
      ...(!options.noService && !options.facts && {services:[service]})}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,answer))
  },undefined,async query=>{sent.push(query);return result},()=>assert.fail('another primary call'),undefined,async (outcome,cue)=>{
    detail=cue
    return afterSearch(data.language,outcome,async phase=>phase==='reserve'?{state:'RESERVED',claim:'a'}:{state:'DONE'},
      reserve=>async req=>{
        extras++
        assert.ok(await reserve('fixture',900))
        const body=JSON.parse(req.contents[0]!.parts[0]!.text!)
        assert.deepEqual(body,{language:data.language,...outcome})
        assert.deepEqual(Object.keys(body).sort(),['language','result','townKnown','stop','count',
          ...(outcome.waitingFor?['waitingFor']:[])].sort())
        assert.doesNotMatch(JSON.stringify(req),/Ogledna|Detelinara|Novi Sad|SPENS|Promenada|resolutionId|privateLabel|latitude|longitude/u)
        guide=req.systemInstruction.parts[0]!.text
        return envelope({reply},'STOP',usage)
      },cue)
  })
  assert.equal(primary,1)
  assert.equal(extras,output.mapAck?0:1)
  assert.equal(output.reply,output.mapAck?'':reply)
  return {output,detail,sent,guide}
}

test('a known on-site job uses the supplied town or district without repeating a question for the city',async()=>{
  for(const locationAllowed of [true,false]){
    const first=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
      {intent:'REQUEST',status:'ASK',services:[service],reply:'Gde se radi?'})))
    const next={...input,facts:first.facts,locationAllowed,requestId:'b',text:city}
    const {request}=modelRequest(next)
    assert.match(request.systemInstruction.parts[0]!.text,/ON_SITE[^.\n]*grad[^.\n]*stops/u)
    assert.match(request.systemInstruction.parts[0]!.text,/deo grada, ulicu ili orijentir/u)
    assert.equal(JSON.stringify(request.generationConfig.responseJsonSchema).includes('"SEARCH"'),locationAllowed)
    assert.equal(contextOf(request).known.services[0].modes[0],'ON_SITE')
    const cityOnly=await runInterview(next,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
      {intent:'REQUEST',status:'ASK',reply:{action:locationAllowed?'DETAIL':'PICK',next:'time',stops:[{city}],question:reply}})))
    assert.deepEqual(cityOnly.facts.locations,[city])
    assert.equal(cityOnly.reply,reply)
    const picked=await runInterview({...next,requestId:'c',facts:cityOnly.facts,text:'Na Detelinari.'},
      async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
        {intent:'REQUEST',status:'ASK',reply:{action:'PICK',next:'time',stops:[{city,neighborhood:district}],question:reply}})),
      undefined,()=>assert.fail('a district does not require an address lookup'))
    assert.deepEqual(picked.facts.locations,[district+', '+city])
    assert.equal(picked.facts.mapRequest,undefined)
  }
})

test('a missed, ambiguous or unavailable search retains a grounded district as orientation only',async()=>{
  for (const state of ['missing','several','unavailable'] as const){
    const {output,detail,guide,sent}=await attempt(state)
    assert.deepEqual(sent,[street+', '+city])
    assert.deepEqual(output.facts.mapRequest?.queries,sent)
    assert.deepEqual(output.facts.mapRequest?.suggestions,[state])
    assert.equal(output.mapAck,undefined)
    assert.deepEqual(output.facts.locations,[district+', '+city])
    const pin=startingPin(output.facts.locations![0]!,'RS',false,null)
    assert.ok(pin?.district && !pin.provided)
    assert.deepEqual(detail,state==='several'?{cue:'district',form:'number'}:'district')
    assert.match(guide,/Deo grada je već poznat/u)
  }
  const {output,sent,detail}=await attempt(point)
  assert.deepEqual(sent,[street+', '+city])
  assert.equal(output.mapAck,true)
  assert.deepEqual(output.facts.mapRequest?.suggestions,[point])
  assert.deepEqual(output.facts.locations,[city])
  assert.equal(detail,undefined)
})

test('no invented district, unverified approach note or wrong city becomes a location',async()=>{
  for (const [text,neighborhood,town] of [
    ['Novi Sad, Ogledna 16.',district,city],
    ['Na Detelinari, Ogledna 16.','Tajni ulaz 2',city],
    ['Na Detelinari, Ogledna 16.',district,'Kikinda'],
  ] as const){
    const {output,detail,sent}=await attempt('missing',{text,stops:[{...stop,neighborhood,city:town}]})
    assert.deepEqual(output.facts.locations,[town])
    assert.deepEqual(sent,[street+', '+town])
    assert.deepEqual(detail,{cue:undefined,form:'number'})
  }
})

test('a first unsuccessful search is not a service outage and does not require a manual pin',async()=>{
  const named='Ulica Pozorišna'
  const first=await attempt('missing',{text:named+', '+city,stops:[{city,lookup:{phrase:named}}]})
  assert.deepEqual(first.detail,{cue:undefined,form:'street'})
  assert.match(first.guide,/Pretraga je radila.*bez završnog broja/u)
  const numbered=await attempt('missing',{text:street+', '+city,stops:[{city,lookup:{phrase:street}}]})
  assert.match(numbered.guide,/Broj je već naveden/u)
  const unavailable=await attempt('unavailable',{text:street+', '+city,stops:[{city,lookup:{phrase:street}}]})
  assert.equal(unavailable.detail,undefined)
  assert.match(unavailable.guide,/Pretraga je nedostupna/u)
  for(const row of [first,numbered,unavailable]){
    assert.equal(row.sent.length,1)
    assert.equal(row.output.mapAck,undefined)
    assert.doesNotMatch(row.guide,/Pozorišna|Ogledna|Novi Sad/u)
  }
})

test('a number correction after a district miss still uses the authorized street and city only',async()=>{
  const first=await attempt('missing')
  const follow=await attempt(point,{facts:first.output.facts,text:'Ipak broj 18.',stops:[
    {city,neighborhood:district,lookup:{phrase:'18',extend:true}},
  ]})
  assert.deepEqual(follow.sent,['Ogledna 18, '+city])
  assert.equal(follow.output.mapAck,true)
})

test('a landmark supplied after an earlier miss does not prompt for another manual pin',async()=>{
  const first=await attempt('missing',{text:'Kod SPENS-a u Novom Sadu.',stops:[{city,lookup:{phrase:'SPENS'}}]})
  assert.equal(first.detail,undefined)
  const second=await attempt('missing',{facts:first.output.facts,text:'Zapravo kod Promenade.',stops:[
    {city,lookup:{phrase:'Promenada'}},
  ]})
  assert.deepEqual(second.sent,['Promenada, '+city])
  assert.equal(second.detail,'retried')
  assert.match(second.guide,/Ne ponavljajte pitanje o ručnom izboru/u)
})

test('a city-only clarification and a later unsuccessful landmark use different guides',async()=>{
  const first=await runInterview({...input,text:'Treba mi krečenje u Novom Sadu.'},
    async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
      {intent:'REQUEST',status:'ASK',services:[service],reply:{action:'DETAIL',next:'time',stops:[{city}],question:reply}})))
  const follow=await attempt('several',{facts:first.facts,text:'Kod SPENS-a.',stops:[{city,lookup:{phrase:'SPENS'}}]})
  assert.equal(follow.detail,'refined')
  assert.deepEqual(follow.sent,['SPENS, '+city])
  assert.match(follow.guide,/Nadovežite se na dopunu/u)
  assert.doesNotMatch(follow.guide,/ponudite|ručno označi/u)
})

test('Serbian district inflections and both alphabets preserve only registry labels',async()=>{
  for(const [text,neighborhood,label] of [
    ['На Детелинари у Новом Саду, Ogledna 16.','Детелинара',district],
    ['U Novom Sadu na Limanu II, Ogledna 16.','Liman II','Liman II'],
    ['Na Telepu u Novom Sadu, Ogledna 16.','Telep','Telep'],
  ] as const){
    const {output,sent}=await attempt('missing',{text,stops:[{...stop,neighborhood}]})
    assert.deepEqual(output.facts.locations,[label+', '+city])
    assert.deepEqual(sent,[street+', '+city])
  }
})

test('a later landmark keeps the previous unconfirmed district but not a contrary one',async()=>{
  const first=await attempt('missing',{text:'Prevoz sa Detelinare, kod SPENS-a u Novom Sadu.',
    stops:[{city,neighborhood:district,lookup:{phrase:'SPENS'}}]})
  const next=await attempt('missing',{text:'Kod Promenade.',facts:first.output.facts,
    stops:[{city,lookup:{phrase:'Promenada'}}]})
  assert.deepEqual(next.output.facts.locations,[district+', '+city])
  assert.deepEqual(next.sent,['Promenada, '+city])
  assert.equal(next.detail,'district')
  assert.equal(next.output.mapAck,undefined)
  const moved=await attempt('missing',{text:'Nije tu, zapravo na Telepu kod Promenade.',facts:first.output.facts,
    stops:[{city,neighborhood:district,lookup:{phrase:'Promenada'}}]})
  assert.deepEqual(moved.output.facts.locations,[city])
  assert.notEqual(moved.detail,'district')
  const town=await attempt('missing',{text:'U Kikindi, kod Promenade.',facts:first.output.facts,
    stops:[{city:'Kikinda',lookup:{phrase:'Promenada'}}]})
  assert.deepEqual(town.output.facts.locations,['Kikinda'])
  assert.deepEqual(town.sent,['Promenada, Kikinda'])
})

test('manual actions cannot attach a district that only the model named',async()=>{
  for(const action of ['DETAIL','PICK','SEARCH'] as const){
    for(const neighborhood of ['Telep','Jugovićevo']){
      const stop={city,neighborhood,...(action==='SEARCH'&&{lookup:null})}
      const out=await runInterview({...input,text:'Prevoz u Novom Sadu, nije navedena adresa.'},
        async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
          intent:'REQUEST',status:'ASK',services:[service],reply:{action,stops:[stop],next:'time',
            ...(action!=='SEARCH'&&{question:reply})}})),
        undefined,()=>assert.fail('no authorized lookup'),undefined,undefined,async()=>reply)
      assert.deepEqual(out.facts.locations,[city])
      assert.equal(out.mapAck,undefined)
      assert.equal(out.facts.mapRequest,undefined)
    }
  }
})

test('a district in the city slot cannot silently move the map either',async()=>{
  for(const [label,expected] of [['Telep, Novi Sad',[city]],['Jugovićevo',undefined]] as const){
    const out=await runInterview({...input,text:'Prevoz u Novom Sadu.'},
      async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
        intent:'REQUEST',status:'ASK',services:[service],
        reply:{action:'PICK',stops:[{city:label}],next:'time',question:reply}})))
    assert.deepEqual(out.facts.locations,expected)
    assert.equal(out.mapAck,undefined)
  }
})

test('ordered districts never swap between two named stops, including an outage',async()=>{
  const text='Iz Novog Sada, na Detelinari kod SPENS-a, na Telep kod Promenade.'
  const points=(a:string,b:string)=>[
    {city,neighborhood:a,lookup:{phrase:'SPENS'}},
    {city,neighborhood:b,lookup:{phrase:'Promenada'}},
  ]
  const wrong=await attempt('missing',{text,stops:points('Telep',district)})
  assert.deepEqual(wrong.output.facts.locations,[city,city])
  assert.deepEqual(wrong.sent,['SPENS, '+city,'Promenada, '+city])
  for (const status of ['missing','unavailable'] as const){
    const correct=await attempt(status,{text,stops:points(district,'Telep')})
    assert.deepEqual(correct.output.facts.locations,[district+', '+city,'Telep, '+city])
    assert.deepEqual(correct.sent,status==='missing'?wrong.sent:['SPENS, '+city])
    assert.deepEqual(correct.output.facts.mapRequest?.suggestions,[status,status])
    assert.equal(correct.output.mapAck,undefined)
  }
})

test('reset and changed route size do not inherit a district from a different step',async()=>{
  const first=await attempt('missing')
  const next=await attempt('missing',{text:'Kod SPENS-a do Promenade.',facts:first.output.facts,
    stops:[{city,lookup:{phrase:'SPENS'}},{city,lookup:{phrase:'Promenada'}}]})
  assert.deepEqual(next.output.facts.locations,[city,city])
  const clear=await runInterview({...input,text:'Počnimo iznova u Novom Sadu.',facts:first.output.facts,requestId:'clear'},
    async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{intent:'REQUEST',status:'ASK',
      clear:['places'],reply:{action:'PICK',next:'time',stops:[{city}],question:reply}})))
  assert.deepEqual(clear.facts.locations,[city])
})

test('both a named area and a followup answer leave the wording to the model',async()=>{
  for (const cue of ['district','refined','retried','choices',undefined] as const) {
    const text='Po čemu se prepoznaje željeno mesto?'
    const actual=await afterSearch(input.language,{result:'several',stop:1,count:1,townKnown:true},
      async phase=>phase==='reserve'?{state:'RESERVED',claim:'r'}:{state:'DONE'},
      reserve=>async req=>{
        assert.ok(await reserve('fixture',900))
        assert.match(req.systemInstruction.parts[0]!.text,/procenite šta osobi najviše pomaže/u)
        const guide=req.systemInstruction.parts[0]!.text
        assert.match(guide,/Jednim prirodnim pitanjem.*detalj koji razlikuje/u)
        assert.match(guide,/Ne ponavljajte već rešeno pitanje/u)
        assert.doesNotMatch(guide,/vidi predloge|ponudite|ručno označi|Pitajte samo za obližnji/u)
        if (cue==='retried') assert.match(guide,/bez ponavljanja istog pitanja drugim rečima/u)
        assert.deepEqual(JSON.parse(req.contents[0]!.parts[0]!.text!),{
          language:input.language,result:'several',stop:1,count:1,townKnown:true})
        return envelope({reply:text},'STOP',usage)
      },cue)
    assert.equal(actual,text)
  }
})

test('an unknown job with a missed lookup still asks for the service, not for a hidden map',async()=>{
  const {output,guide,detail}=await attempt('missing',{noService:true})
  assert.deepEqual(output.facts.services,[])
  assert.equal(detail,undefined)
  assert.match(guide,/waitingFor=service/)
})

test('a route clarification distinguishes departure, an intermediate stop and the destination without disclosing the route',async()=>{
  for (const [i,role] of [/polazište/u,/usputnoj/u,/odredište/u].entries()) {
    const outcome={result:'several' as const,stop:i+1,count:3,townKnown:true}
    const reply='Koji je najbliži ulaz?'
    const actual=await afterSearch(input.language,outcome,
      async phase=>phase==='reserve'?{state:'RESERVED',claim:'s'}:{state:'DONE'},
      reserve=>async req=>{
        assert.ok(await reserve('fixture',900))
        assert.match(req.systemInstruction.parts[0]!.text,role)
        assert.deepEqual(JSON.parse(req.contents[0]!.parts[0]!.text!),{language:input.language,...outcome})
        return envelope({reply},'STOP',usage)
      })
    assert.equal(actual,reply)
  }
})

test('an area by itself is not an address hit and several supplies no count',async()=>{
  for (const result of ['manual','several'] as const) {
    const outcome={result,stop:1,count:1,townKnown:true}
    const reply='Gde Vam odgovara?'
    let calls=0
    const actual=await afterSearch(input.language,outcome,
      async phase=>phase==='reserve'?{state:'RESERVED',claim:'a'}:{state:'DONE'},
      reserve=>async req=>{
        calls++
        assert.ok(await reserve('fixture',900))
        assert.match(req.systemInstruction.parts[0]!.text,
          result==='manual'?/tačna lokacija nije pronađena/u:/broj i nazivi nisu poznati/u)
        assert.deepEqual(JSON.parse(req.contents[0]!.parts[0]!.text!),{language:input.language,...outcome})
        return envelope({reply},'STOP',usage)
      },result==='manual'?'district':undefined)
    assert.equal(actual,reply)
    assert.equal(calls,1)
  }
})
