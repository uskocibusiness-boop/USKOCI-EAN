import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type InterviewFacts, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { newMapRequest, pendingStreet } from '../../supabase/functions/_shared/interview/map-request.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { processGeo } from '../../supabase/functions/_shared/places/geo.ts'
import { base, envelope, task } from './dialogue.mts'

const input={...base,requestId:'first',locationAllowed:true}
const city='Novi Sad'
const facts=():InterviewFacts=>({services:[],locations:[city]})
const find=(text:string,phrase:string,patch:Partial<InterviewInput>={})=>
  newMapRequest({...input,text,...patch},facts(),[{stop:1,phrase}])?.queries[0]

test('a model may change Serbian case and script, preserving every character of the house token',()=>{
  for (const [text,name] of [
    ['Kod Trga Kapljica 759.','Trg Kapljica 759'],
    ['Код Трга Капљица 759.','Trg Kapljica 759'],
    ['Kod Trga Kapljica 759, ujutro.','Трг Капљица 759'],
    ['Код Трга Капљица 17а.','Трг Капљица 17а'],
    ['Kod Trga Kapljica 17a.','Trg Kapljica 17a'],
    ['Kod Trga Kapljica 17/2.','Trg Kapljica 17/2'],
    ['Kod Trga Kapljica 17-19.','Trg Kapljica 17-19'],
    ['Српско народно позориште.','Srpsko narodno pozorište'],
    ['Srpsko narodno pozorište.','Српско народно позориште'],
    ['Ispred Srpskog narodnog pozorišta.','Српско народно позориште'],
    ['Код Џез клуба.','Džez klub'],
    ['У Његошевом музеју.','Njegošev muzej'],
    ['U Čeličnom muzeju.','Челични музеј'],
  ] as const) assert.equal(find(text,name),name+', '+city,text)

  const text='Код Трга Капљица 759.'
  for (const patch of [{market:'HR'},{locationAllowed:false},{role:'WORKER' as const}]) {
    assert.equal(find(text,'Trg Kapljica 759',patch),undefined)
  }
})

test('a numeric fragment, skipped token, altered letter or contact cannot authorize a lookup',()=>{
  for (const number of ['1759','7590','759a','759а','759/2','759 / 2','759-761','759 – 761',
    '759⁄2','759 ∕ 2','759／2','759·2',
    '759.25','759:30','759,50','759 22','759 + 9','759A/3','759_A','759 A.','758']) {
    for (const noun of ['Trg','Trga']) {
      assert.equal(find(noun+' Kapljica '+number,'Trg Kapljica 759'),undefined,number)
    }
  }
  for (const [text,name] of [
    ['Kod Trga Kapljica 759','Trg Kapljica'],
    ['Kod Trga Kapljica 759a','Trg Kapljica 759а'],
    ['Kod Trga Kapljica 759a','Trg Kapljica 759b'],
    ['Kod Trga Kapljica 759/2','Trg Kapljica 759/3'],
    ['Kod Trga Kapljica, 759','Trg Kapljica 759'],
    ['Kod Trga Kapljica\n759','Trg Kapljica 759'],
    ['Kod Trga Kapljica. 759','Trg Kapljica 759'],
    ['Kod Trga Kapljica, kasnije 759','Trg Kapljica 759'],
    ['Kod Trga drugih Kapljica 759','Trg Kapljica 759'],
    ['Код Трга Капљица 759','Trg Kaplica 759'],
    ['Код Челичног моста','Celicni most'],
    ['Ђорђев музеј','Djordjev muzej'],
    ['Нови Сад','Novi Sad'],
    ['Novi Sad','Нови Сад'],
    ['Kod Trga Kapljica 060 000 0000','Trg Kapljica 060'],
    ['Kod Trga Kapljica 759@example.invalid','Trg Kapljica 759'],
  ] as const) assert.equal(find(text,name),undefined,text)
})

test('an extension cannot use part of a fraction or repeat the city in another script',()=>{
  const prior=facts()
  prior.mapRequest={turnId:'old',queries:['Primer ulica, '+city],suggestions:['missing']}
  const extend=(text:string,phrase:string)=>newMapRequest({...input,text,facts:prior},facts(),
    [{stop:1,phrase,extend:true}])?.queries[0]
  for (const separator of ['⁄','∕','／','·']) {
    assert.equal(extend('17'+separator+'2','17'),undefined)
    assert.equal(extend('2 '+separator+' 17','17'),undefined)
  }
  assert.equal(extend('Нови Сад','Нови Сад'),'Primer ulica, '+city)
  assert.equal(extend('Novi Sad','Novi Sad'),'Primer ulica, '+city)
  assert.equal(extend('Нови Град','Нови Град'),'Primer ulica Нови Град, '+city)
})

test('a city supplied later continues the original private span, even across Serbian digraphs',()=>{
  for (const [text,name,original] of [
    ['Želja mi je danas kod Trga Kapljica 759a u podne.','Трг Капљица 759a','trga kapljica 759a'],
    ['Жеља ми је код Трга Капљица 759 у подне.','Trg Kapljica 759','трга капљица 759'],
    ['Ljubav prema džez muzici u Njegoševom muzeju.','Његошев музеј','njegoševom muzeju'],
    ['Kod LJUB-a.','ЉУБ','ljub'],
  ] as const) {
    const prior:InterviewFacts={services:[]}
    assert.equal(newMapRequest({...input,text},prior,[{stop:1,phrase:name}]),undefined)
    const marker=prior.pendingStreet
    assert.ok(marker,text)
    assert.equal(marker.start,text.toLowerCase().indexOf(original))
    assert.equal(marker.size,original.length)
    assert.equal(JSON.stringify(prior).includes(original),false)
    const next:InterviewInput={...input,text:city,requestId:'second',facts:prior,history:[
      {role:'user',text},{role:'assistant',text:'U kom gradu?'},
    ]}
    assert.deepEqual(pendingStreet(next),{stop:1,phrase:original})
    const hint=[{stop:1,phrase:'',extend:true}]
    assert.deepEqual(newMapRequest(next,facts(),hint)?.queries,[original+', '+city])
    if (original.includes('759')) {
      const short={...prior,pendingStreet:{...marker,size:marker.size-1}}
      assert.equal(newMapRequest({...next,facts:short},facts(),hint),undefined)
    }
  }
})

test('case and script changes in the owner dialogue are preserved without authorizing a new search',()=>{
  const history=[{role:'user' as const,text:'Trg Kapljica 759',sharedLocation:true as const},
    {role:'assistant' as const,text:'Да ли сте код Трга Капљица 759?'}]
  const next={...input,history,text:'Да, тамо.'}
  const {contents}=modelRequest(next).request
  assert.equal(JSON.parse(contents[0]!.parts[0]!.text!).text,history[0]!.text)
  assert.equal(contents[1]!.parts[0]!.text,history[1]!.text)
  assert.equal(newMapRequest(next,facts(),[{stop:1,phrase:'Trg Druženja 759'}]),undefined)
})

test('a city already in context produces a single RS search via the actual adapter and a fake transport',async()=>{
  for (const [text,phrase] of [
    ['Код Трга Капљица 759.','Trg Kapljica 759'],
    ['Српско народно позориште.','Srpsko narodno pozorište'],
  ] as const) {
    const calls:string[]=[]
    const reply=phrase.includes('759')?'Да ли сте код Трга Капљица 759?':'Postoji li drugi orijentir?'
    const answer=await runInterview({...input,text,facts:facts()},
      async()=>envelope({status:'ASK',intent:'REQUEST',reply:{action:'SEARCH',next:'time',stops:[{city,lookup:{phrase}}]},services:task.services}),undefined,async query=>{
        const result=await processGeo({mode:'SEARCH',inline:true,confirm:true,text:query},async step=>{
          calls.push(step)
          return {market:'RS',language:'sr-Latn'}
        },{enabled:'enabled',token:'fixture',transport:async url=>{
          calls.push(url.searchParams.get('countrycodes')+' '+url.searchParams.get('q'))
          return Response.json([45.26,45.29].map(lat=>({lat,lon:19.82,display_name:'Primer, Novi Sad',
            address:{country_code:'rs',city,leisure:'Primer'}})))
        }})
        return 'candidates' in result && result.candidates.length>1 ? 'several' : 'missing'
      },undefined,undefined,async outcome=>{assert.equal(outcome.result,'several');return reply})
    assert.deepEqual(calls,['BEGIN','rs '+phrase+', '+city])
    assert.deepEqual(answer.facts.mapRequest?.suggestions,['several'])
    assert.equal(answer.reply,reply)
  }
})
