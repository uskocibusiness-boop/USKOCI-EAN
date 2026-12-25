import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React from 'react'
import ts from 'typescript'
import * as worker from '../../src/account/worker.ts'
import * as logic from '../../src/account/logic.ts'
import * as region from '../../src/region/index.ts'
import * as territories from '../../src/places/territories.ts'
import * as quantities from '../../src/i18n/quantities.ts'
import { work as labels } from '../../src/i18n/strings/work.ts'

const require=createRequire(import.meta.url)
const {renderToStaticMarkup}=require('react-dom/server')
const owner='10e6085a-b42d-45c9-81a4-e637e13149b4'
const work={userId:owner,version:2,active:true,areas:[],services:[],bio:'Profil je sačuvan.'}
const empty={id:'5bf48a07-0bc0-46b7-839b-f94ed52f83d6',role:'WORKER',stage:'EMPTY',baseProfileVersion:2}
const ready={...empty,id:'88b2a2b6-79cd-4da4-b7a5-a2a03e686256',stage:'READY'}
const person={id:owner,reviews:0,rating:null}
const failed={isError:true,error:new Error('offline')}
const loading={isPending:true,isFetching:true}
const compiled=['work','profile','work-photos'].map(name=>ts.transpileModule(
  readFileSync(new URL('../../src/account/'+name+'.tsx',import.meta.url),'utf8'),
  {fileName:name+'.tsx',compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX}},
).outputText)

type Control={testID?:string;label?:string;detail?:string;disabled?:boolean;onPress?:()=>void;
  end?:React.ReactNode;children?:React.ReactNode}
// Keep the real screens and handlers. Native controls only record their props.
function screen(which:'work'|'person'|'public',primary:object,drafts:object,language:'sr-Latn'|'sr-Cyrl'='sr-Latn',viewer=owner,reputation:object={}) {
  const buttons=new Map<string,Control>(),requests:string[]=[],routes:string[]=[],photos:string[][]=[]
  const noop=()=>null, box=(p:Control)=>p.children
  const control=(p:Control)=>{
    if(p.testID) buttons.set(p.testID,p)
    if(p.label) buttons.set(p.label,p)
    return p.children
  }
  const read=(op:string)=>({isFetching:false,isPending:false,isError:false,
    ...(op==='drafts.list'?drafts:op==='work.person' && which==='work'?reputation:primary),refetch:()=>requests.push(op)})
  const go=(route:string)=>routes.push(route)
  const t=(s:string,args?:{n:number})=>(language==='sr-Cyrl' ? labels[s as keyof typeof labels]?.[language] ?? s : s)
    .replace('{n}',String(args?.n??''))
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:box,ActivityIndicator:noop,StyleSheet:{create:(s:object)=>s},useWindowDimensions:()=>({width:360,fontScale:1})},
    'expo-router':{router:{navigate:go,push:go},useIsFocused:()=>true,useLocalSearchParams:()=>({id:owner})},
    '@tanstack/react-query':{useQueryClient:noop},'@/auth/account':{useAccount:()=>({account:{userId:viewer,profile:{},preferences:{}}})},
    '@/data/requests':{useRead:read,useCommand:()=>({pending:false,clear:noop})},'@/data/rpc':{Failure:class extends Error{}},
    '@/data/errors':{explain:noop},'@/jobs/problem':{issue:noop},'@/i18n':{useT:()=>t,useLocale:()=>({t,language})},
    '@/media':{PhotoButton:control},
    '@/jobs/photos':{JobPhotos:({ids}:{ids:string[]})=>{photos.push(ids);return 'gallery'}},
    '@/ui/theme':{color:{}},'@/ui/icons':new Proxy({},{get:()=>noop}),'@/ui/art':{Art:noop},
    '@/ui/controls':{Row:control,Touch:control,IconButton:(p:Control)=>{control(p);return p.testID??null},Button:control,T:box,LinkButton:control,Notice:noop},
    '@/ui/page':{Empty:()=> 'create',Rule:noop,Screen:(p:Control)=>React.createElement(React.Fragment,null,
      p.end && React.createElement('header',null,p.end),p.children),Sheet:noop},
    '@/ui/loading':{ListLoading:()=> 'pending',Reveal:box},
    './worker.ts':worker,'./service-capacity':{CapacityHelp:noop,CapacityBadge:noop},'./logic.ts':logic,'@/region':region,
    '@/places/territories':territories,'@/i18n/quantities':quantities,
    './shared.tsx':{Group:box,Section:box,Portrait:noop,useContactChange:()=>({pending:false}),
      Retry:({reload}:{reload:()=>void})=>control({testID:'retry',onPress:reload,children:'retry'}),useVisit:noop},
  }
  function load(i:number) {
    const out:Record<string,React.ComponentType>={}
    new Function('exports','require',compiled[i]!)(out,(key:string)=>mocks[key]??{})
    return out
  }
  mocks['./work-photos']=load(2)
  const first=load(0)
  mocks['./work.tsx']=first
  const view=which==='work'?first.WorkScreen:which==='public'?load(1).PersonScreen:load(1).ProfileScreen
  const text=renderToStaticMarkup(React.createElement(view!))
  const press=(id:string)=>{
    const p=buttons.get(id)
    assert.ok(p?.onPress && !p.disabled,id)
    p.onPress()
  }
  return {buttons,press,requests,routes,text,photos}
}

test('the public profile shows an unrated state once and keeps ratings accessible without written comments',()=>{
  const view=(reviews:number)=>screen('public',{data:{
    person:{...person,name:'Ana',reviews,rating:reviews?5:null},
    ratings:reviews ? [{id:'r',comment:'  ',score:5,asWorker:true}] : [],
  }},{data:[]},'sr-Latn',empty.id)
  const fresh=view(0)
  assert.match(fresh.text,/Još nema ocena/)
  assert.doesNotMatch(fresh.text,/Komentari|Nema komentara/)
  assert.ok(!fresh.buttons.has('Sve ocene'))
  const rated=view(1)
  assert.doesNotMatch(rated.text,/Komentari|Nema komentara|Još nema ocena/)
  assert.ok(rated.buttons.has('Sve ocene'))
})

test('only active work samples appear between the public bio and ratings, including a profile without a bio',()=>{
  const photoIds=['first','second']
  const profile={...work,photoIds,mediaIds:['private'],publicMediaIds:['task']}
  const view=(data:object,viewer:string)=>screen('public',{data:{person:{...person,name:'Ana'},work:data,
    ratings:[{id:'r',comment:'Odličan rad.',score:5,asWorker:true}]}},{data:[]},'sr-Latn',viewer)
  for (const viewer of [owner,empty.id]) {
    const active=view(profile,viewer)
    assert.match(active.text,/Profil je sačuvan.*gallery.*Odličan rad/)
    assert.deepEqual(active.photos,[photoIds])
    assert.ok(!active.buttons.has('work-photos-edit'))
    assert.deepEqual(view({...profile,bio:null},viewer).photos,[photoIds])
    for (const other of [{...profile,active:false},{...profile,photoIds:[]},{...profile,photoIds:undefined}])
      assert.deepEqual(view(other,viewer).photos,[])
  }
  const paused=screen('work',{data:{...profile,active:false}},{data:[]})
  assert.match(paused.text,/Profil je sačuvan.*gallery.*Radovi će biti vidljivi.*Profil je na pauzi/)
  assert.ok(paused.buttons.has('work-photos-edit'))
  assert.deepEqual(paused.photos,[photoIds])
  assert.ok(!screen('work',{data:null},{data:[]}).buttons.has('work-photos-edit'))
})

test('zaglavlje nudi izmenu, istu reputaciju i javni profil, a radovi se vide pre usluga',()=>{
  const service={id:'a',label:'Obrada fotografija',modes:['REMOTE'],capacity:'PRIVATE'}
  const data={...work,photoIds:['a'],services:[service]}
  const rated={person:{...person,reviews:3,rating:4.67}}
  for(const [language,word] of [['sr-Latn','ocene'],['sr-Cyrl','оцене']] as const) {
    const page=screen('work',{data},{data:[]},language,owner,{data:rated})
    assert.match(page.text,new RegExp('<header>worker-edit</header>.*4,67.*3 '+word+'.*gallery.*Obrada fotografija'))
    page.press('worker-ratings')
    page.press('work-public')
    assert.deepEqual(page.routes,['/ocene/'+owner,'/osoba/'+owner])
    assert.ok(page.buttons.has('work-photos-edit'))
  }
  for(const missing of [loading,failed,{data:{person:{...rated.person,id:empty.id}}}]) {
    const page=screen('work',{data},{data:[]},'sr-Latn',owner,missing)
    assert.doesNotMatch(page.text,/4,67|3 ocene|Još nema ocena/)
    assert.ok(!page.buttons.has('worker-ratings'))
    page.press('work-public')
    assert.deepEqual(page.routes,['/osoba/'+owner])
  }
  const beforeFirstSave=screen('work',{data:null},{data:[]},'sr-Latn',owner,{data:rated})
  assert.match(beforeFirstSave.text,/4,67.*3 ocene.*create/)
  assert.ok(!beforeFirstSave.buttons.has('worker-edit'))
  assert.ok(!beforeFirstSave.buttons.has('work-photos-edit'))
  beforeFirstSave.press('worker-ratings')
  beforeFirstSave.press('work-public')
  assert.deepEqual(beforeFirstSave.routes,['/ocene/'+owner,'/osoba/'+owner])
  const fresh=screen('work',{data:work},{data:[]},'sr-Latn',owner,{data:{person}})
  assert.doesNotMatch(fresh.text,/Još nema ocena/)
  assert.ok(!fresh.buttons.has('worker-ratings'))
  assert.ok(fresh.buttons.has('work-photos-edit'))
})

test('samo radni profil prikazuje usluge i predaju, javni prikaz ostavlja opis i ocene',()=>{
  const localExchange={city:'Novi Sad',countryCode:'RS',note:'Skriveno'}
  const service={id:'a',label:'Servis bicikala',modes:['REMOTE'],capacity:'PRIVATE'}
  const active={...work,services:[
    {...service,handoff:{required:true,localExchange}},
    {...service,id:'b',label:'Popravka torbi',handoff:{required:true,shippingCountries:['RS']}},
  ]}
  const personData={person:{...person,name:'Ana',reviews:1,rating:5},work:active,
    ratings:[{id:'rating',comment:'Sve po dogovoru.',score:5,asWorker:true}]}
  const own=screen('work',{data:active},{data:[]})
  assert.match(own.text,/Servis bicikala.*Lična predaja · Novi Sad.*Popravka torbi.*Slanje predmeta · Srbija/)
  assert.doesNotMatch(own.text,/Skriveno/)
  assert.equal(own.text.match(/Lična predaja|Slanje predmeta/g)?.length,2)
  for (const page of [
    screen('public',{data:personData},{data:[]}),
    screen('public',{data:personData},{data:[]},'sr-Latn',empty.id),
    screen('public',{data:{...personData,work:{active:true,bio:active.bio,services:[],areas:[]}}},{data:[]},'sr-Latn',empty.id),
  ]) {
    assert.match(page.text,/Profil je sačuvan.*Sve po dogovoru/)
    assert.ok(page.buttons.has('Sve ocene'))
    assert.doesNotMatch(page.text,/Servis bicikala|Lična predaja|Slanje predmeta|Novi Sad|Srbija|Skriveno|Popravka torbi/)
    assert.deepEqual(page.requests,[])
  }
  const both={...work,services:[{...service,handoff:{required:true,localExchange,shippingCountries:['RS']}}]}
  const cyr=screen('work',{data:both},{data:[]},'sr-Cyrl')
  assert.match(cyr.text,/Лична предаја · Novi Sad.*Слање предмета · Србија/)
  const paused={...personData,work:{...active,active:false}}
  for (const primary of [{data:paused},{...failed,data:personData}]) {
    const screenText=screen('public',primary,{data:[]},'sr-Latn',empty.id).text
    assert.doesNotMatch(screenText,/Profil je sačuvan|Servis bicikala|Predaja|Lična predaja|Slanje predmeta|Novi Sad|Srbija/)
  }
})

test('svaka usluga ima svoje područje, a objedinjeni indeks i mesta nikad ne izlaze na javni profil',()=>{
  const country={territoryIds:['country:RS'],areas:['Srbija']}
  const profile={...work,territories:[{id:'country:RS',name:'Srbija',kind:'COUNTRY'}],services:[
    {id:'a',label:'Krečenje',modes:['ON_SITE'],capacity:'PRIVATE',territoryIds:['gn:3194360'],areas:['Novi Sad']},
    {id:'b',label:'Prevoz',modes:['ON_SITE','REMOTE'],capacity:'BUSINESS',...country},
  ]}
  for(const language of ['sr-Latn','sr-Cyrl'] as const) {
    const own=screen('work',{data:profile},{data:[]},language)
    const [city,all]=language==='sr-Latn'?['Novi Sad','Srbija']:['Нови Сад','Србија']
    assert.match(own.text,new RegExp('Krečenje.*'+city+'.*Prevoz.*'+all))
    assert.equal(own.text.split(all).length,2,'the combined area is not shown as a shared rule')
    assert.doesNotMatch(own.text,/country:RS|gn:|3194360/)
    for(const viewer of [owner,empty.id]) {
      const page=screen('public',{data:{person:{...person,name:'Ana'},ratings:[],work:profile}},{data:[]},language,viewer)
      assert.doesNotMatch(page.text,/Krečenje|Prevoz|Novi Sad|Нови Сад|Srbija|Србија|BUSINESS|PRIVATE/)
      assert.match(page.text,/Profil je sačuvan/)
    }
  }
})

test('zajedničko mesto pripada svakoj odgovarajućoj usluzi, a opis je iznad podešavanja',()=>{
  const profile={...work,radiusKm:17,areas:[{placeId:'gn:3194360',name:'Novi Sad'}],services:[
    {id:'a',label:'Prevod',modes:['REMOTE'],capacity:'BUSINESS'},
    {id:'b',label:'Pratnja',modes:['ON_SITE'],capacity:'PRIVATE'},
  ]}
  const own=screen('work',{data:profile},{data:[]})
  assert.match(own.text,/PrevodNa daljinuPratnjaNa lokacijiNovi Sad · Do 17 km/)
  assert.equal(own.text.split('Novi Sad').length,2)
  assert.match(own.text,/Profil je sačuvan\..*Aktivan profil/)
  const two=screen('work',{data:{...profile,services:[
    {...profile.services[0],modes:['ON_SITE','REMOTE']},profile.services[1],
  ]}},{data:[]})
  assert.match(two.text,/PrevodNa lokaciji i na daljinuNovi Sad.*PratnjaNa lokacijiNovi Sad/)
  const other=screen('public',{data:{person:{...person,name:'Ana'},work:profile,ratings:[]}},{data:[]},'sr-Latn',empty.id)
  assert.match(other.text,/Profil je sačuvan/)
  assert.doesNotMatch(other.text,/Prevod|Pratnja|Novi Sad|Do 17 km/)
})

test('spor ili neuspešan spisak nacrta ne zaklanja profil i ponavlja se samo taj upit',()=>{
  for(const extra of [loading,failed,{...failed,data:[ready]}]){
    const page=screen('work',{data:work},extra)
    assert.match(page.text,/Profil je sačuvan/)
    assert.equal(page.buttons.get('worker-toggle')?.disabled,false)
    assert.equal(page.buttons.has('worker-edit'),false)
    assert.equal(page.buttons.has('worker-continue'),false)
    if('isError' in extra) {
      page.press('worker-drafts-retry')
      assert.deepEqual(page.requests,['drafts.list'])
      page.press('Svi nacrti')
      assert.deepEqual(page.routes,['/nacrti'])
    }
  }
})

test('pri neuspehu glavnog upita ostaju provera profila i istorija, bez pogrešne izmene ili pauze',()=>{
  for(const primary of [failed,{...failed,data:work},{data:{...work,userId:empty.id}}]){
    const page=screen('work',primary,{data:[empty,ready]})
    assert.doesNotMatch(page.text,/Profil je sačuvan|create/)
    for(const id of ['worker-edit','worker-toggle','worker-continue']) assert.equal(page.buttons.has(id),false)
    page.press('retry')
    assert.deepEqual(page.requests,['work.profile'])
    page.press('Svi nacrti')
    assert.deepEqual(page.routes,['/nacrti'])
  }
})

test('pauza ostaje vidljiva nezavisno od spiska, osvežavanje spiska zaključava samo nastavak izmene',()=>{
  const paused={data:{...work,active:false}}
  const refreshing=screen('work',paused,{data:[ready],isFetching:true})
  assert.match(refreshing.text,/Profil je na pauzi/)
  assert.equal(refreshing.buttons.get('worker-toggle')?.disabled,false)
  assert.equal(refreshing.buttons.get('worker-continue')?.disabled,true)
  assert.equal(refreshing.buttons.has('worker-edit'),false)
  const resolved=screen('work',paused,{data:[{...ready,baseProfileVersion:1}]})
  assert.equal(resolved.buttons.get('worker-edit')?.disabled,false)
  assert.equal(resolved.buttons.has('worker-continue'),false)
  assert.match(screen('work',paused,failed).text,/Profil je na pauzi/)
})

test('prečica nastavlja započet profil, a prvi unos je i dalje dostupan preko istorije',()=>{
  const page=screen('work',{data:work},{data:[empty,ready]})
  page.press('worker-continue')
  page.press('Svi nacrti')
  assert.deepEqual(page.routes,['/nova?role=WORKER&draftId='+ready.id,'/nacrti'])
  const only=screen('work',{data:work},{data:[empty]})
  only.press('worker-continue')
  assert.deepEqual(only.routes,['/nova?role=WORKER&draftId='+empty.id])
  const lost=screen('work',{data:null},failed)
  assert.doesNotMatch(lost.text,/create/)
  lost.press('worker-drafts-retry')
  assert.deepEqual(lost.requests,['drafts.list'])
  assert.match(screen('work',{data:null},{data:[]}).text,/create/)
})

test('oznaka nacrta zahteva uspešno čitanje sopstvenog profila i odgovarajuću verziju',()=>{
  const first={data:[{...ready,baseProfileVersion:0}]}
  const status=(main:object,list:object=first)=>screen('person',main,list).buttons.get('Radni profil')?.detail
  assert.equal(status(loading),undefined)
  assert.equal(status(failed),undefined)
  assert.equal(status({data:{person:{...person,id:empty.id},work:null}}),undefined)
  assert.equal(status({data:{person,work:null}}),'Nacrt')
  assert.equal(status({data:{person,work:null}},{data:[ready]}),undefined)
  assert.equal(status({data:{person,work:null}},{...first,...failed}),undefined)
  assert.equal(status({data:{person,work}},failed),'Aktivan profil')
  assert.equal(status({data:{person,work:{...work,active:false}}},loading),'Profil je na pauzi')
})

test('isti vidljiv ulaz za izmenu ostaje iznad usluga i otvara postojeći razgovor bez novog nacrta',()=>{
  const label='Izmenite radni profil'
  const clean=screen('work',{data:work},{data:[]})
  assert.equal(clean.buttons.get(label),clean.buttons.get('worker-edit'))
  assert.ok(clean.buttons.get(label))
  for(const stage of ['EMPTY','ASK','READY','REVIEW','BLOCK']){
    const draft={...ready,stage}
    const page=screen('work',{data:work},{data:[draft]})
    assert.ok(page.buttons.get(label))
    assert.deepEqual(page.buttons.get(label),page.buttons.get('worker-continue'))
    assert.ok([...page.buttons.keys()].indexOf(label)<[...page.buttons.keys()].indexOf('worker-toggle'))
    page.press(label)
    assert.deepEqual(page.routes,['/nova?role=WORKER&draftId='+draft.id])
    assert.deepEqual(page.requests,[])
  }
  const retry=screen('work',{data:work},failed)
  assert.equal(retry.buttons.get(label),retry.buttons.get('worker-drafts-retry'))
  retry.press(label)
  assert.deepEqual(retry.requests,['drafts.list'])
  assert.equal(screen('work',{data:work},loading).buttons.get(label)?.disabled,true)
  const expired=screen('work',{data:work},{data:[{...ready,baseProfileVersion:1}]})
  assert.equal(expired.buttons.get(label),expired.buttons.get('worker-edit'))
  assert.equal(screen('work',{data:null},{data:[]}).buttons.has(label),false)
})
