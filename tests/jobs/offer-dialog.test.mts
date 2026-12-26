import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
import {QueryClient} from '@tanstack/react-query'
import React,{act,createElement as h} from 'react'
import ts from 'typescript'
import * as status from '../../src/account/capacity.ts'
import * as agreements from '../../src/agreements/models.ts'
import * as theme from '../../src/ui/theme.ts'
import * as format from '../../src/jobs/format.ts'
import * as offer from '../../src/jobs/offer.ts'
import {deadlinePassed} from '../../src/jobs/deadline.ts'
import * as applicantOrder from '../../src/jobs/applicant-order.ts'
import * as applicationHistory from '../../src/jobs/application-history.ts'
import {catalog} from '../../src/i18n/catalog.ts'
import {applications} from '../../src/i18n/strings/applications.ts'
import * as region from '../../src/region/index.ts'
import {countText} from '../../src/i18n/quantities.ts'

const require=createRequire(import.meta.url)
const {createRoot}=require('react-dom/client')
const noop=()=>null
type Control={tone?:string;muted?:boolean;scrollFooterOnShortScreen?:boolean;testID?:string;label?:string;detail?:string;children?:React.ReactNode;numberOfLines?:number;footer?:React.ReactNode;keyboard?:boolean;accessibilityLabel?:string;end?:React.ReactNode;
  onPress?():void;onChangeText?(v:string):void;onChange?(v:boolean):void;disabled?:boolean;checked?:boolean;visible?:boolean}

test('prijava, izbor i odluke o saradnji koriste podatke konkretne prijave',async context=>{
  const doc={nodeType:9,addEventListener:noop,removeEventListener:noop,activeElement:null,body:null,defaultView:{}}
  doc.defaultView={document:doc,HTMLIFrameElement:class{}}
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root=createRoot({nodeType:1,nodeName:'DIV',tagName:'DIV',ownerDocument:doc,addEventListener:noop,removeEventListener:noop})
  const active=new Set<Control>()
  const inDeclaration=React.createContext(false)
  const declared=new Set<Control>()
  const display={width:320,height:590,fontScale:1.6}
  function widget(p:Control) {
    const inside=React.useContext(inDeclaration)
    React.useLayoutEffect(()=>{
      active.add(p)
      if (inside) declared.add(p)
      return ()=>{active.delete(p);declared.delete(p)}
    })
    const body=p.visible===false ? null : h(React.Fragment,null,...React.Children.toArray([p.end,p.children,p.footer]).filter(React.isValidElement))
    return p.testID==='provider-disclosure' ? h(inDeclaration.Provider,{value:true},body) : body
  }
  const get=(id:string)=>[...active].find(p=>p.testID===id)
  const text=()=>[...active].map(p=>React.Children.toArray(p.children).filter(v=>typeof v==='string'||typeof v==='number').join('')).join(' ')
  const press=(id:string)=>act(async()=>{
    const item=get(id)
    assert.ok(item?.onPress && !item.disabled,id)
    await item.onPress()
  })
  let language='sr-Latn',route=''
  const t=(key:string,args?:Record<string,string>)=>(language==='sr-Cyrl'?catalog[key]?.['sr-Cyrl']??key:language==='en' && Object.hasOwn(applications,key)
    ? applications[key as keyof typeof applications].en : key).replace(/\{(\w+)\}/g,(_,v:string)=>args?.[v]??'')
  const person={id:'worker',name:'Osoba iz prijave',rating:4.8,reviews:3,avatarId:null}
  const task={title:'Usluga po dogovoru',state:'OPEN',timeKind:'FLEXIBLE',durationMinutes:75,
    mode:'ON_SITE',places:[{city:'Kikinda'}],exactPlaces:[{privateLabel:'Skriveni broj'}],people:3}
  const row={id:'a',version:5,taskVersion:8,task,state:'PENDING',worker:person,capacity:'BUSINESS',
    amount:123400,selectionAmount:123399,basis:'TOTAL',currency:'RSD',covers:2,note:'Sav materijal je uključen.'}
  let data:object=row,closed=0
  const calls:[string,object][]=[]
  const cache=new QueryClient({defaultOptions:{queries:{gcTime:Infinity}}})
  let selectionFailed=false,rereads=0
  let listRequest:Record<string,unknown>={}
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:widget,ScrollView:widget,Modal:widget,KeyboardAvoidingView:widget,Pressable:widget,
      FlatList:({data,renderItem}:{data:object[];renderItem:(row:{item:object})=>React.ReactNode})=>
        data.length?renderItem({item:data[0]}):null,
      StyleSheet:{create:(s:object)=>s},Keyboard:{dismiss:noop,isVisible:()=>false,addListener:()=>({remove:noop})},
      useWindowDimensions:()=>display},
    'react-native-safe-area-context':{useSafeAreaInsets:()=>({top:20,bottom:10,left:0,right:0})},
    'react-native-reanimated':{useReducedMotion:()=>true},
    'expo-router':{useIsFocused:()=>true,router:{replace:(path:string)=>{route=path},push:(path:string)=>{route=path}}},'@tanstack/react-query':{useQueryClient:()=>cache},
    '@/data/pages':{usePages:(_:string,args:Record<string,unknown>)=>{
      listRequest=args
      return {data,items:[data]}
    }},'./applicant-order':applicantOrder,'@/account/logic':{accountId:noop},
    '@/auth/account':{useAccount:()=>({account:{userId:'me',profile:{market:'RS'}}})},'./application-history':applicationHistory,
    '@/account/shared':{useVisit:()=>()=>()=>true,Portrait:noop},'./shared':{Portrait:noop},'./capacity':status,
    '@/ui/controls':{T:widget,Touch:widget,Button:widget,IconButton:widget,Field:widget,Check:widget,
      LinkButton:widget,Row:widget,Notice:widget},
    '@/ui/theme':theme,'@/ui/page':{Screen:widget,Sheet:widget,Rule:noop},'@/ui/art':{Art:noop},
    '@/ui/icons':new Proxy({},{get:()=>noop}),'@/ui/loading':{Reveal:widget},
    '@/i18n':{useLocale:()=>({t,language}),useT:()=>t},'@/i18n/quantities':{countText,timeAgo:noop},
    '@/data/requests':{useRead:()=>({data,refetch:()=>{rereads++}}),useCommand:()=>({clear:noop,run:async(op:string,body:object)=>{
      calls.push([op,body]);return selectionFailed ? undefined : {id:'receipt'}
    }})},
    '@/region':region,'./format':format,'./use-deadline':{useDeadline:(until?:string|null)=>deadlinePassed(until)},
    './offer':offer,'@/jobs/offer':offer,'./problem':{issue:noop},'@/jobs/problem':{issue:noop},
    './models':agreements,'./refresh':{needsAgreementRead:noop,refreshAgreement:noop},
  }
  function load(file:string) {
    const code=ts.transpileModule(readFileSync(new URL('../../src/'+file+'.tsx',import.meta.url),'utf8'),{
      fileName:file+'.tsx',compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX},
    }).outputText
    const out:Record<string,React.ComponentType<Record<string,unknown>>>={}
    new Function('exports','require',code)(out,(key:string)=>mocks[key]??{})
    return out
  }
  mocks['@/account/person-dialog']=load('account/person-dialog')
  mocks['@/account/service-capacity']=load('account/service-capacity')
  mocks['./card']=load('jobs/card')
  const {ApplicationDetail:application,Applications}=load('jobs/applications')
  const agreement=load('agreements/action').ActionSheet!
  const show=()=>act(async()=>root.render(h(application,{id:'a'})))
  const action=(name:string,restricted=false)=>act(async()=>root.render(h(agreement,{key:name,action:name,
    g:{id:'g',version:3,task,person,events:[],state:'AWAITING',owner:true,restricted},close:()=>{closed++},reload:noop})))
  try {
    await context.test('avatars open the pending queue, while history and links to an individual remain unfiltered',async check=>{
      check.after(()=>{data=row})
      data={...row,taskId:'task',task:null,mine:false}
      const all={taskId:'task',firstSubmitted:true,omitWithdrawn:true}
      const job={...task,id:'task',mine:true,currency:'RSD',free:2,pending:1}
      const showQueue=(props:Record<string,unknown>)=>act(async()=>root.render(h(Applications,{job,expired:false,...props})))
      await showQueue({key:'queue',queue:true})
      assert.deepEqual(listRequest,{...all,pending:true})
      assert.match(text(),/Na čekanju/)
      assert.equal(get('all-applicants')?.label,'Sve prijave')
      await press('all-applicants')
      assert.deepEqual(listRequest,all)
      assert.equal(get('all-applicants'),undefined)
      for(const extra of [{focusId:'a',queue:true},{expired:true,queue:true},{job:{...job,free:0},queue:true},{}]) {
        await showQueue({key:JSON.stringify(extra),...extra})
        assert.deepEqual(listRequest,all)
        assert.equal(get('all-applicants'),undefined)
      }
    })
    await context.test('u listi su samo iznos, jedinica i odlomak, a dodir otvara celu prijavu',async check=>{
      check.after(()=>{language='sr-Latn';data=row})
      const note='Mogu danas.\n\n\nPonesem i alat. '+'🟩'.repeat(185)+' Kraj.'
      const candidate={...row,taskId:'task',task:null,mine:false,note,minimum:123398}
      const list=(priceMode:string,changes={})=>act(async()=>{
        data={...candidate,...changes}
        root.render(h(Applications,{job:{...task,id:'task',mine:true,currency:'RSD',priceMode},expired:false}))
      })
      await list('MY_PRICE')
      assert.match(text(),/Osoba iz prijave/)
      const plainPrice=()=>assert.doesNotMatch(text(),/Prihvata vašu cenu|Predlaže cenu|Prihvata vaš budžet|· predlog|Accepts your price|Proposed price|· proposal/)
      plainPrice()
      assert.match(text(),/ukupno.*2 osobe/)
      assert.ok([...active].some(p=>p.children==='2 osobe' && p.tone==='action' && !p.muted))
      assert.ok([...active].some(p=>p.tone==='price' && /233,99 RSD/.test(String(p.children))))
      assert.match(text(),/1\.?233,99 RSD/)
      assert.ok(get('provider-info'))
      assert.doesNotMatch(text(),/Čeka vaš izbor|Izjava izvršioca|prava potrošača/)
      assert.match(text(),/Trgovac/)
      const unchanged=route
      await press('provider-info')
      assert.equal(route,unchanged)
      assert.match(text(),/prava potrošača prema trgovcu/)
      await press('provider-info')
      assert.doesNotMatch(text(),/prava potrošača prema trgovcu/)
      const preview=[...active].find(p=>p.numberOfLines===3 && String(p.children).startsWith('Mogu'))
      assert.match(String(preview?.children),/^Mogu danas\. Ponesem i alat\. 🟩+…$/u)
      await press('candidate-a')
      assert.equal(route,'/prijava/a')
      data={...row,note}
      await show()
      assert.ok([...active].some(p=>p.children===note))
      for(const [covers,expected] of [[1,'1 osoba'],[2,'2 osobe'],[3,'3 osobe'],[5,'5 osoba'],[6,'6 osoba']] as const) {
        await list('OFFERS',{covers})
        assert.ok([...active].some(p=>p.children===expected && p.tone==='action' && !p.muted))
      }
      const proposed={amount:123400,minimum:123400,selectionAmount:123400,note:'  '}
      await list('OFFERS',proposed)
      plainPrice()
      assert.match(text(),/1\.?234 RSD/)
      await list('MY_PRICE',{basis:'HOURLY'})
      plainPrice()
      assert.match(text(),/1\.?233,99 RSD.*po satu po osobi/)
      await list('MY_PRICE',{agreementId:'g',state:'SELECTED'})
      plainPrice()
      assert.match(text(),/1\.?233,99 RSD/)
      language='en'
      await list('MY_PRICE')
      plainPrice()
      assert.match(text(),/1,?233\.99 RSD|RSD\s*1,?233\.99/)
      await list('OFFERS',proposed)
      plainPrice()
      assert.match(text(),/1,?234 RSD|RSD\s*1,?234/)
      assert.doesNotMatch(text(),/Mogu danas/)
      for (const state of [{state:'DECLINED'},{selectionAmount:null},{taskId:'other'}]) {
        await list('MY_PRICE',state)
        assert.doesNotMatch(text(),/Accepts your price|Proposed price/)
      }
      await list('MY_PRICE',{agreementId:'g',state:'SELECTED'})
      assert.doesNotMatch(text(),/Accepts your price|Proposed price/)
      await press('candidate-a')
      assert.equal(route,'/dogovor/g')
      await press('candidate-note-a')
      assert.equal(route,'/prijava/a')
      await press('candidate-person-a')
      assert.equal(route,'/dogovor/g')
      assert.doesNotMatch(text(),/Dogovoreno|Agreed/)
      await list('MY_PRICE',{blocked:true})
      assert.ok(!get('candidate-a') && !text().includes('Mogu danas'))
    })
    await context.test('neparna podela prikazuje raspon do izbora i tačan iznos u potvrdi',async check=>{
      check.after(()=>{data=row})
      const job={...task,id:'task',mine:true,currency:'RSD',free:3,people:3,priceMode:'MY_PRICE'}
      const list=async (changes:object)=>{
        data={...row,taskId:'task',task:null,mine:false,...changes}
        await act(async()=>root.render(h(Applications,{job,expired:false})))
      }
      const team={covers:2,minimum:666666,amount:666667,selectionAmount:666667}
      const solo={covers:1,minimum:333333,amount:333334,selectionAmount:333334}
      await list(team)
      assert.match(text(),/6\.666,66 – 6\.666,67 RSD/)
      await list(solo)
      assert.match(text(),/3\.333,33 – 3\.333,34 RSD/)
      data={...row,...solo,task:job,mine:false}
      await show()
      assert.match(text(),/3\.333,33 – 3\.333,34 RSD/)
      await press('offer-select')
      assert.equal(text().match(/3\.333,33/g)?.length,1)
      assert.equal(text().match(/3\.333,34 RSD/g)?.length,2)
      await list({...solo,selectionAmount:333333})
      assert.match(text(),/3\.333,33 RSD/)
      assert.doesNotMatch(text(),/3\.333,34/)
      await list({...team,selectionAmount:666666})
      assert.match(text(),/6\.666,66 RSD/)
      assert.doesNotMatch(text(),/6\.666,67/)
      await list({...team,agreementId:'g',state:'SELECTED'})
      assert.match(text(),/6\.666,67 RSD/)
      assert.doesNotMatch(text(),/6\.666,66/)
    })
    await context.test('ponuda i izbor prikazuju istu cenu, uslove, svojstvo i javno mesto',async()=>{
      await show()
      assert.equal(get('application')?.scrollFooterOnShortScreen,true)
      assert.match(text(),/4,8 \(3\)/)
      assert.match(text(),/1\.?233,99/)
      await press('offer-select')
      await press('offer-confirmation-back')
      assert.ok(!get('confirm-offer'))
      assert.doesNotMatch(text(),/Čeka vaš izbor|Pitajte u porukama|Izjava izvršioca/)
      assert.equal(get('application-ask')?.label,'Pošaljite poruku')
      assert.deepEqual(calls,[])
      await press('offer-select')
      assert.equal(text().match(/1\.?233,99/g)?.length,2)
      assert.doesNotMatch(text(),/· predlog/)
      assert.match(text(),/Iznos je predlog\. Konačnu cenu/)
      assert.match(text(),/Kikinda.*1 h 15 min/)
      assert.match(text(),/Sav materijal je uključen/)
      assert.match(text(),/prava potrošača prema trgovcu/)
      assert.match(text(),/Jedan dogovor važi za celu ekipu\. Prekid oslobađa sva mesta iz ove prijave\./)
      assert.doesNotMatch(text(),/Skriveni broj/)
      await press('confirm-offer')
      assert.deepEqual(calls,[['applications.select',{id:'a',version:5,taskVersion:8,capacity:'BUSINESS',amount:123399,confirm:true}]])
    })
    await context.test('izmena zatvara staru potvrdu, odustajanje ne odbija prijavu',async()=>{
      const count=calls.length
      await show()
      await press('offer-select')
      data={...row,version:6,capacity:'PRIVATE'}
      await show()
      assert.ok(!get('confirm-offer'))
      await press('offer-decline')
      await press('offer-confirmation-back')
      assert.ok(!get('confirm-offer'))
      assert.equal(calls.length,count)
    })
    await context.test('izjava pripada izvršiocu, a uz moju prijavu datumu podnošenja',async check=>{
      const previous={...display}
      check.after(()=>{data=row;Object.assign(display,previous)})
      const owner={...person,id:'owner',name:'Jelena'}
      const worker={...person,id:'worker',name:'Milan'}
      const application={...row,worker,task:{...task,owner,zone:'Europe/Belgrade'},appliedAt:'2026-12-25T08:15:00Z'}
      const inside=(s:string)=>[...declared].some(p=>typeof p.children==='string' && p.children.startsWith(s))
      for (const [width,fontScale] of [[411,1],[320,2]] as const) {
        Object.assign(display,{width,fontScale})
        data={...application,mine:false}
        await show()
        assert.ok(inside(worker.name) && inside('Trgovac') && !inside('Podneta '))
        assert.ok(!text().includes(owner.name) && get('offer-select'))
        assert.equal(get('offer-select')?.label,'Izaberite ekipu')
        data={...application,covers:1,mine:false}
        await show()
        assert.equal(get('offer-select')?.label,'Izaberite osobu')
        data={...application,mine:true}
        await show()
        assert.ok(text().includes(owner.name) && !text().includes(worker.name))
        assert.ok(!inside(owner.name) && inside('Podneta ') && inside('Vi · Trgovac'))
        assert.equal([...active].filter(p=>p.testID==='provider-info').length,1)
        const oldRoute=route
        await press('provider-info')
        assert.match(text(),/I fizičko lice/)
        assert.equal(route,oldRoute)
        await press('provider-info')
        assert.ok(get('offer-withdraw') && !get('offer-select'))
      }
    })
    await context.test('moja prijava prikazuje poslatu izjavu i poruku čak i sa starim odgovorom servera',async()=>{
      const before=calls.length
      for(const capacity of ['BUSINESS','PRIVATE']) {
        data={...row,mine:true,capacity,task:{...task,owner:person},capacities:['PRIVATE','BUSINESS']}
        await show()
        assert.ok(!get('application-receipt'))
        assert.doesNotMatch(text(),/Čeka se izbor|Vaša izjava/)
        assert.ok(text().includes(capacity==='BUSINESS'?'Vi · Trgovac':'Vi · Privatno lice'))
        assert.doesNotMatch(text(),/Naručilac može da vam piše/)
        assert.match(text(),/Sav materijal je uključen/)
        assert.doesNotMatch(text(),/I fizičko lice|Pre nego što se potrošač/)
        assert.ok(!get('edit-application-capacity') && !get('send-capacity'))
        await press('provider-info')
        assert.match(text(),/I fizičko lice/)
        assert.ok(!get('edit-application-capacity') && !get('send-capacity'))
        await press('provider-info')
        assert.ok(get('offer-withdraw'))
      }
      assert.equal(calls.length,before)
      data=row
    })
    await context.test('moji uslovi, iznos pri izboru i dogovor ostaju odvojeni od javne cene',async check=>{
      const previous={...display},before=calls.length
      check.after(()=>{data=row;language='sr-Latn';Object.assign(display,previous)})
      const job={...task,id:'task',owner:{...person,id:'owner',name:'Lea'},currency:'RSD',zone:'Europe/Belgrade',
        basis:'TOTAL',priceMode:'MY_PRICE',amount:1000000}
      const mine={...row,task:job,mine:true,worker:{...person,id:'me'},amount:666667,minimum:666666,selectionAmount:666667}
      for(const [width,fontScale] of [[390,1],[320,1.5],[320,2]] as const) {
        Object.assign(display,{width,fontScale})
        data=mine
        await show()
        assert.match(text(),/Ceo zadatak.*Zadatak · 3 osobe.*10\.000 RSD.*Vaša prijava.*6\.666,66 – 6\.666,67 RSD.*2 osobe.*Lea/)
        await press('application-chat')
        assert.equal(route,'/razgovor/a')
        await press('application-open-job')
        assert.equal(route,'/zadatak/task')
        data={...mine,selectionAmount:666666}
        await show()
        assert.match(text(),/Ako vas sada izaberu.*6\.666,66 RSD.*Poslata prijava.*6\.666,66 – 6\.666,67 RSD/)
        // TOTAL 1,000,002 / 5 gives slots [200001,200001,200000,200000,200000].
        // The first slot went to someone else. Selection now takes slots 2 and 3.
        data={...mine,task:{...job,amount:1000002,people:5,free:4,applied:'PENDING'},
          amount:400002,minimum:400000,selectionAmount:400001,selectionStatus:'ELIGIBLE'}
        await show()
        assert.match(text(),/Ako vas sada izaberu\s+4\.000,01 RSD.*2 osobe.*Poslata prijava\s+4\.000 – 4\.000,02 RSD/)
        data={...mine,agreementId:'g',agreementState:'ACTIVE',state:'SELECTED',selectionAmount:666666}
        await show()
        assert.match(text(),/Dogovor.*6\.666,66 RSD.*Poslata prijava.*6\.666,66 – 6\.666,67 RSD/)
        assert.ok(!get('offer-withdraw') && get('application-chat'))
        await press('application-agreement')
        assert.equal(route,'/dogovor/g')
      }
      const single={...mine,covers:1,amount:500000,minimum:500000,selectionAmount:500000}
      data={...single,task:{...job,amount:500000,people:1}}
      await show()
      assert.match(text(),/Zadatak i vaša prijava.*5\.000 RSD.*1 osoba/)
      assert.equal(text().match(/5\.000 RSD/g)?.length,1)
      data={...single,task:{...job,priceMode:'OFFERS',basis:null,amount:null,people:1}}
      language='sr-Cyrl'
      await show()
      assert.match(text(),/Цео задатак.*Траже се понуде.*Ваша понуда.*5\.000 RSD.*1 особа/)
      language='sr-Latn'
      data={...mine,task:{...job,basis:'PER_PERSON',amount:250000},amount:500000,minimum:500000,selectionAmount:500000}
      await show()
      assert.match(text(),/2\.500 RSD.*po osobi.*Vaša prijava.*5\.000 RSD.*ukupno.*2 osobe/)
      data={...mine,task:{...job,basis:'HOURLY',amount:250000},amount:250000,minimum:250000,selectionAmount:250000,basis:'HOURLY'}
      await show()
      assert.match(text(),/2\.500 RSD.*po satu po osobi.*Vaša prijava.*2\.500 RSD.*po satu po osobi.*2 osobe/)
      assert.doesNotMatch(text(),/ukupno|5\.000 RSD/)
      data={...mine,task:{...job,restricted:true},suggestedService:'Izvan profila'}
      await show()
      assert.match(text(),/Zadatak nije dostupan.*6\.666,66 – 6\.666,67 RSD.*2 osobe.*Sav materijal/)
      assert.doesNotMatch(text(),/Lea|Kikinda|Usluga po dogovoru|10\.000 RSD|Izvan profila/)
      assert.ok(!get('application-open-job') && !get('application-chat'))
      assert.equal(calls.length,before)
    })
    await context.test('moja povučena prijava vodi na proveru zadatka bez ponovnog slanja',async check=>{
      check.after(()=>{data=row})
      const start=calls.length
      const job={...task,id:'task',owner:person,applied:null,free:1,priceMode:'OFFERS'}
      const prior={...row,task:job,mine:true,state:'WITHDRAWN',selectionAmount:null}
      data={...prior,state:'PENDING'}
      await show()
      await press('offer-withdraw')
      assert.match(text(),/Možete ponovo da se prijavite dok je zadatak otvoren i ima slobodnih mesta/)
      data=prior
      await show()
      assert.match(text(),/Povučena/)
      assert.match(text(),/Sav materijal je uključen/)
      assert.equal(get('offer-withdraw'),undefined)
      assert.equal(get('confirm-offer'),undefined)
      async function openTask(expected:string) {
        const button=get('application-open-job')
        assert.equal(button?.accessibilityLabel??button?.label,button?.accessibilityLabel?task.title+', Pogledajte zadatak':'Pogledajte zadatak')
        assert.equal(get('application-open-job')?.detail,undefined)
        route=''
        await press('application-open-job')
        assert.equal(route,expected)
      }
      await openTask('/zadatak/task?from=withdrawal')
      for(const changes of [{priceMode:'MY_PRICE'},{state:'CLOSED'},{free:0},{applied:'PENDING'},
        {applied:'SELECTED'},{applied:'DECLINED'},{applied:'WITHDRAWN'}]) {
        data={...prior,task:{...job,...changes}}
        await show()
        await openTask('/zadatak/task?from=withdrawal')
      }
      for(const changes of [{state:'DECLINED'},{state:'EXPIRED'},{state:'SELECTED'},{mine:false}]) {
        data={...prior,...changes}
        await show()
        await openTask('/zadatak/task')
      }
      assert.equal(calls.length,start)
    })
    await context.test('primedba je obavezna i privatna dok se ne izabere deljenje',async()=>{
      const count=calls.length
      const before=closed
      await action('object')
      assert.ok(get('agreement-submit')?.disabled)
      await act(async()=>get('agreement-note')!.onChangeText!('Još jedan deo'))
      assert.equal(get('agreement-share-note')?.checked,false)
      assert.match(text(),/Druga strana neće videti ovu belešku\./)
      await act(async()=>get('agreement-share-note')!.onChange!(true))
      assert.doesNotMatch(text(),/Druga strana neće videti ovu belešku\./)
      await act(async()=>get('agreement-share-note')!.onChange!(false))
      assert.match(text(),/Druga strana neće videti ovu belešku\./)
      await press('agreement-submit')
      assert.deepEqual(calls.slice(count),[['agreements.object',{id:'g',version:3,confirm:true,detail:'Još jedan deo',shareDetail:false}]])
      assert.equal(closed,before+1)
    })
    await context.test('potvrda završetka ne nudi ocenu ni unos beleške pre potvrde',async()=>{
      const count=calls.length
      await action('confirm')
      assert.ok(!get('agreement-note')&&!get('rate-5'))
      await press('agreement-submit')
      assert.deepEqual(calls.slice(count),[['agreements.confirm',{id:'g',version:3,confirm:true}]])
    })
    await context.test('ocena i komentar dele obrazac koji ostaje dostupan uz tastaturu',async()=>{
      const count=calls.length
      await act(async()=>root.render(h(agreement,{key:'review',action:'review',close:noop,reload:noop,
        g:{id:'g',version:4,task,person,events:[],state:'DONE',owner:true,mayReview:true}})))
      assert.equal(get('agreement-form')?.keyboard,true)
      assert.ok(get('agreement-submit')?.disabled)
      await act(async()=>get('agreement-note')!.onChangeText!('U dogovoreno vreme'))
      await press('rate-5')
      await press('agreement-submit')
      assert.deepEqual(calls.slice(count),[['agreements.review',{id:'g',version:4,confirm:true,score:5,detail:'U dogovoreno vreme'}]])
    })
    await context.test('prekid ograničenog dogovora ne prikazuje osobu niti nudi deljenje',async()=>{
      const count=calls.length
      const before=closed
      await action('cancel',true)
      assert.ok(get('agreement-submit')?.disabled)
      assert.doesNotMatch(text(),/Osoba iz prijave/)
      await act(async()=>get('agreement-note')!.onChangeText!('Razlog'))
      assert.ok(!get('agreement-share-note'))
      assert.match(text(),/Druga strana neće videti ovu belešku\./)
      await press('agreement-form-back')
      assert.equal(closed,before+1)
      assert.equal(calls.length,count)
    })
    await context.test('prekid oslobađa samo mesta koja pokriva jedna prijava',async()=>{
      const before=calls.length
      for (const name of ['accept','cancel','propose']) for (const covers of [1,2]) {
        const g={id:'g',version:3,task,person,covers,events:[],owner:true,restricted:false,
          state:name==='accept'?'CANCEL_PENDING':'ACTIVE',cancelByMe:false}
        await act(async()=>root.render(h(agreement,{key:name+covers,action:name,g,close:noop,reload:noop})))
        assert.equal(text().includes('Prekid obuhvata celu ekipu.'),covers===2)
        if (name!=='propose') {
          assert.match(text(),/Ostali dogovori/)
          assert.match(text(),/pitanja rada i plaćanja rešavate međusobno/)
        } else {
          assert.match(text(),/Dogovor ostaje otvoren/)
          assert.equal(text().includes('Ostali dogovori'),covers===2)
        }
        await press('agreement-form-back')
      }
      assert.equal(calls.length,before)
    })
    await context.test('izbor odbijen nakon popune sa drugog uređaja traži nov broj mesta i obe liste pri povratku',async()=>{
      const affected=[['tasks.get',{id:'task'}],['applications.list',{taskId:'task'},'pages'],
        ['applications.list',{taskId:'task',pending:true},'pages'],['home.feed',{}],['agreements.list',{},'pages']]
      const unrelated=['account.self',{}]
      for (const key of [...affected,unrelated]) cache.setQueryData(key,'pre')
      data=row
      selectionFailed=true
      const start=calls.length
      await show()
      await press('offer-select')
      await press('confirm-offer')
      assert.equal(calls.length,start+1)
      assert.equal(rereads,1)
      for (const key of affected) assert.equal(cache.getQueryState(key)?.isInvalidated,true,JSON.stringify(key))
      assert.equal(cache.getQueryState(unrelated)?.isInvalidated,false)
    })
  } finally {await act(async()=>root.unmount());cache.clear()}
})
