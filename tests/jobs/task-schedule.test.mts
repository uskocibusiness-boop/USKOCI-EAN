import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React, { act, createElement as h } from 'react'
import ts from 'typescript'
import * as region from '../../src/region/index.ts'
import * as deadline from '../../src/jobs/deadline.ts'
import * as offer from '../../src/jobs/offer.ts'
import * as capacity from '../../src/jobs/apply-capacity.ts'
import * as format from '../../src/jobs/format.ts'
import * as serviceCapacity from '../../src/account/capacity.ts'
import { countText } from '../../src/i18n/quantities.ts'
import * as agreements from '../../src/agreements/models.ts'
import * as ledger from '../../src/account/ledger.ts'
import * as drafts from '../../src/schedule/draft.ts'
import * as dates from '../../src/schedule/dates.ts'
import * as plan from '../../src/schedule/day-plan.ts'
import * as theme from '../../src/ui/theme.ts'
import { reportTarget } from '../../src/support/model.ts'

const require = createRequire(import.meta.url)
const { createRoot } = require('react-dom/client')
const noop = () => null
type Props = {
  testID?: string; title?: string; label?: string; detail?: string; text?: string; value?:string; children?: React.ReactNode
  accessibilityRole?:string; accessibilityLabel?:string; accessibilityState?:{expanded?:boolean}; style?:{minWidth?:number;minHeight?:number}
  header?: React.ReactNode; footer?: React.ReactNode; end?: React.ReactNode
  visible?: boolean; disabled?: boolean; onPress?(): void; onBack?(): void; onChangeText?(v: string): void
  day?: string; mode?: string; onChange?(checked:boolean):void; onClose?():void; selected?:boolean
}

test('odluke o zadatku i povratak sa rasporeda ostaju vezani za pravi zadatak', async context => {
  context.mock.timers.enable({ apis:['setTimeout','Date'], now: Date.UTC(2027,0,5,8) })
  const doc = { nodeType:9, addEventListener:noop, removeEventListener:noop, activeElement:null, body:null, defaultView:{} }
  doc.defaultView = { document:doc, HTMLIFrameElement:class{} }
  Object.assign(globalThis,{window:doc.defaultView,document:doc,IS_REACT_ACT_ENVIRONMENT:true})
  const root = createRoot({ nodeType:1, nodeName:'DIV', tagName:'DIV', ownerDocument:doc, addEventListener:noop, removeEventListener:noop })
  const nodes = new Set<Props>()
  function view(p: Props) {
    React.useLayoutEffect(() => {
      if (p.visible === false) return
      nodes.add(p)
      return () => {nodes.delete(p)}
    })
    return p.visible === false ? null : h(React.Fragment, null,
      ...React.Children.toArray([p.header??p.end,p.children,p.footer]).filter(React.isValidElement))
  }
  const find = (id:string) => [...nodes].find(n => n.testID === id)
  const get = (id:string) => { const value=find(id); assert.ok(value,id); return value }
  const press = (id:string) => act(async () => {
    const node=get(id)
    assert.ok(node.onPress && !node.disabled,id)
    await node.onPress()
  })
  const copy = () => [...nodes].flatMap(n => [n.text,...React.Children.toArray(n.children)])
    .filter(value => typeof value === 'string').join(' ')
  const route: string[] = []
  const transitions:string[]=[]
  const taskId='22222222-2222-4222-8222-222222222222'
  let previous={name:'zadatak/[id]',params:{id:taskId}}
  const navigation={getState:()=>({index:1,routes:[previous,{name:'dogovor/[id]',params:{id}}]})}
  const writes: string[] = []
  const submissions:unknown[]=[]
  let checked=true,taskStale:number|undefined
  const invalidations: unknown[] = []
  const cancellations: unknown[] = []
  const id='11111111-1111-4111-8111-111111111111'
  const task={id,title:'Primer',version:1,state:'OPEN',mode:'REMOTE',zone:'Europe/Belgrade',currency:'RSD',
    startsAt:'2027-01-06T23:30:00Z',free:3,people:3,workActive:true,capacities:['PRIVATE'],priceMode:'OFFERS',closesAt:null}
  let data: object=task
  let params: Record<string,string>={}
  let returns=0
  const listeners=new Set<(state:string)=>void>()
  const appState={addEventListener:(_:string, callback:(state:string)=>void)=>{
    listeners.add(callback)
    return {remove:()=>listeners.delete(callback)}
  }}
  const preferences={reminders:true}
  const display={width:320,height:570,fontScale:2}
  const controls={Chip:view,Check:view,Button:view,LinkButton:view,IconButton:view,Row:view,Notice:view,Field:view,T:view,Touch:view}
  const card={Fact:view,JobFacts:({extra}:{extra?:React.ReactNode})=>extra??null,PersonName:noop,PriceLine:noop,Slots:noop,Tag:noop}
  const translate=(s:string,values?:Record<string,string>)=>s.replace(/\{(\w+)\}/g,(_,key:string)=>values?.[key]??'')
  const mocks:Record<string,unknown>={
    react:React,'react/jsx-runtime':require('react/jsx-runtime'),
    'react-native':{View:view,StyleSheet:{create:(s:object)=>s},Keyboard:{dismiss:noop},AppState:appState,
      useWindowDimensions:()=>display},
    'expo-router':{router:{push:(path:string)=>route.push(path),
      navigate:(path:string)=>transitions.push('navigate '+path),replace:(path:string)=>transitions.push('replace '+path),
      dismissTo:(path:string)=>transitions.push('dismissTo '+path),
      setParams:(next:Record<string,string>)=>{params={...params,...next}}},
      useNavigation:()=>navigation,useIsFocused:()=>true,useLocalSearchParams:()=>params},
    '@tanstack/react-query':{useQueryClient:()=>({cancelQueries:(a:unknown)=>cancellations.push(a),invalidateQueries:(args:unknown)=>invalidations.push(args)})},
    '@/auth/account':{useAccount:()=>({account:{preferences,userId:'me',profile:{market:'RS'}}})},
    '@/account/shared':{Group:view,Portrait:noop,back:()=>{returns++},useVisit:()=>()=>()=>true},'@/account/service-capacity':{ProviderDisclosure:noop},
    '@/data/requests':{useRead:(op:string,_body:unknown,_enabled:boolean,stale:number)=>{
      if(op==='tasks.get') taskStale=stale
      return {data,fetchStatus:'idle',isFetchedAfterMount:checked}
    },useCommand:()=>({clear:noop,run:async(op:string,body:unknown)=>{
      writes.push(op)
      if(op==='applications.apply') {submissions.push(body);return {id:'fresh'}}
    }})},
    '@/alerts/use-activity':{useActivity:()=>({byTask:new Map(),byThread:new Map()})},
    '@/i18n':{useT:()=>translate,useLocale:()=>({t:translate,language:'sr-Latn'})},'@/i18n/quantities':{timeAgo:noop,countText:noop},
    '@/region':region,'@/schedule/dates':dates,'@/ui/controls':controls,'@/ui/page':{Screen:view,Sheet:view,Rule:noop},
    '@/ui/loading':{Reveal:view,ListLoading:view},'@/ui/theme':theme,'@/ui/icons':new Proxy({},{get:()=>noop}),
    './deadline.ts':deadline,'./offer':offer,'./apply-capacity':capacity,'./format':format,'./problem':{issue:noop},
    './card':card,'@/jobs/card':card,'./capacity-choice':{CapacityChoice:noop,ApplyDeclaration:noop},
    './description':{Description:noop},'@/jobs/description':{Description:noop},'./stops':{ownerStops:noop},
    '@/questions':{PublicQuestions:noop},'@/ui/art':{Art:noop},'./shared.tsx':{Group:view},'./ledger.ts':ledger,
    '@/jobs/stops':{agreementStops:noop},'./models':agreements,
    './refresh':{detailFreshness:noop,observeAccess:()=>noop,agreementAccess:()=>'active',hideAgreement:noop},
    '@/jobs/problem':{issue:noop},'@/account/person-dialog':{PersonDialog:view},
    './dates.ts':dates,'./day-plan.ts':plan,'./agenda.tsx':{Agenda:view},
    './calendar.tsx':{Calendar:(p:Props)=>h(view,{...p,testID:'calendar'}),Periods:noop,Legend:noop,DatePicker:(p:Props)=>h(view,{...p,testID:'pick-date'})},
    './draft.ts':drafts,
  }
  function load(file:string) {
    const source=readFileSync(new URL('../../src/'+file,import.meta.url),'utf8')
    const code=ts.transpileModule(source,{fileName:file,compilerOptions:{target:ts.ScriptTarget.ES2022,
      module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX}}).outputText
    const out:Record<string,React.ComponentType<{id:string}>>={}
    new Function('exports','require',code)(out,(name:string)=>mocks[name]??{})
    return out
  }
  mocks['./use-deadline']=mocks['@/jobs/use-deadline']=load('jobs/use-deadline.ts')
  mocks['./sections']=mocks['@/jobs/sections']=load('jobs/sections.tsx')
  mocks['./apply']=load('jobs/apply.tsx')
  mocks['./applications']={Applications:({queue,focusId}:{queue?:boolean;focusId?:string})=>
    h(view,{testID:queue?'queue':focusId?'one':'all'})}
  const job=load('jobs/details.tsx').JobDetail!
  mocks['@/jobs/details']={JobDetail:job}
  const taskRoute=load('app/zadatak/[id].tsx').default!
  const schedule=load('schedule/screen.tsx').ScheduleScreen!
  mocks['@/i18n/quantities']={timeAgo:noop,countText}
  mocks['@/jobs/format']=format
  mocks['@/jobs/card']=load('jobs/card.tsx')
  mocks['./capacity']=serviceCapacity
  mocks['@/account/service-capacity']=load('account/service-capacity.tsx')
  mocks['./card']=load('agreements/card.tsx')
  mocks['./action']=load('agreements/action.tsx')
  const agreement=load('agreements/details.tsx').AgreementPage!
  const earnings=load('account/earnings.tsx').EarningsScreen!
  const show=(screen:typeof job,value:object,key:string)=>act(async()=>{
    data=value
    root.render(h(screen,{id,key}))
  })
  const target=()=>reportTarget(Object.fromEntries(new URLSearchParams(route.at(-1)?.split('?')[1])))
  const fields=load('schedule/fields.tsx').EntryFields! as React.ComponentType<Record<string,unknown>>
  try {

    await context.test('raspored i izmena ličnog termina čuvaju cenu s jedinicom bez ponovljene oznake',async()=>{
      mocks['@/jobs/format']=format
      const Summary=load('schedule/agenda.tsx').Summary! as React.ComponentType<Record<string,unknown>>
      for (const basis of ['TOTAL','HOURLY']) for (const day of [undefined,'2027-01-07']) {
        const item={id,state:'ACTIVE',mode:'REMOTE',owner:false,zone:'Europe/Belgrade',amount:123456,currency:'RSD',basis}
        await act(async()=>root.render(h(Summary,{item,day})))
        const shown=copy()
        assert.match(shown,/1\.234,56 RSD/)
        assert.ok(shown.includes(basis==='TOTAL'?'ukupno':'po satu po osobi'))
        assert.doesNotMatch(shown,/predlog/)
      }
    })
    await context.test('preklapanje vodi na lokalni dan dogovora i traži sveže stanje po povratku',async()=>{
      await show(job,{...task,calendarConflict:true},'conflict')
      assert.equal(find('apply'),undefined)
      assert.match(copy(),/Lični unos to ne menja/)
      await press('task-schedule')
      assert.equal(route.at(-1),'/raspored?date=2027-01-07')
      assert.deepEqual(invalidations,[{queryKey:['tasks.get',{id}],exact:true,refetchType:'none'}])
      assert.deepEqual(cancellations,[{queryKey:['tasks.get',{id}],exact:true}])
      params=Object.fromEntries(new URLSearchParams(route.at(-1)?.split('?')[1]))
      await show(schedule,{},'planner')
      assert.equal(get('calendar').mode,'DAY')
      assert.equal(get('calendar').day,'2027-01-07')
      get('schedule').onBack!()
      assert.equal(returns,1)
      await show(job,task,'returned')
      assert.ok(get('apply'))
      params={date:'2027-02-29'}
      await show(schedule,{},'planner')
      assert.equal(get('calendar').mode,'WEEK')
      assert.equal(get('calendar').day,'2027-01-05')
      const overnight={...task,calendarConflict:true,startsAt:'2027-01-07T22:00:00Z',endsAt:'2027-01-08T01:00:00Z'}
      await show(job,{...overnight,calendarConflictDate:'2027-01-08'},'overnight')
      await press('task-schedule')
      assert.equal(route.at(-1),'/raspored?date=2027-01-08')
      params=Object.fromEntries(new URLSearchParams(route.at(-1)?.split('?')[1]))
      await show(schedule,{},'next-day')
      assert.equal(get('calendar').day,'2027-01-08')
      await show(job,{...overnight,calendarConflictDate:'2027-02-30'},'invalid-day')
      await press('task-schedule')
      assert.equal(route.at(-1),'/raspored?date=2027-01-07')
      await show(job,{...task,calendarConflict:true,startsAt:null},'unknown-day')
      await press('task-schedule')
      assert.equal(route.at(-1),'/raspored')
    })
    await context.test('nedostupno svojstvo vodi podršci, prijava nepravilnosti ostaje odvojena',async()=>{
      await show(job,{...task,capacities:[]},'capacity')
      assert.equal(find('apply'),undefined)
      await press('task-capacity-help')
      assert.deepEqual(target(),{kind:'TASK',fields:{taskId:id},topic:'SERVICE'})
      await press('detail-more')
      assert.equal(get('task-support').label,'Prijavite nepravilnost')
      await press('task-support')
      assert.deepEqual(target(),{kind:'TASK',fields:{taskId:id},topic:'REPORT'})
      await show(job,{...task,workActive:false},'profile')
      assert.equal(find('task-capacity-help'),undefined)
      const profile=[...nodes].find(node=>node.label==='Otvorite radni profil')
      assert.ok(profile?.onPress)
      await act(async()=>profile.onPress!())
      assert.equal(route.at(-1),'/radni-profil')
    })
    await context.test('iz istorije povlačenja proverava se zadatak pre unosa nove cene',async check=>{
      const prev=params, start=writes.length, nav=transitions.length, cancel=cancellations.length
      check.after(()=>{params=prev;checked=true;writes.length=start;transitions.length=nav;cancellations.length=cancel})
      params={id,from:'withdrawal'}
      checked=false
      const fresh={...task,version:7,capacityHint:'PRIVATE',applicationId:null}
      await show(taskRoute,fresh,'after-withdrawal')
      assert.equal(taskStale,0)
      assert.deepEqual(cancellations.slice(cancel),[{queryKey:['tasks.get',{id}],exact:true}])
      assert.equal(find('apply'),undefined)
      checked=true
      for(const changes of [{applicationId:'newer'},{agreementId:'existing'},{free:0},{state:'CLOSED'},{calendarConflict:true}]) {
        await show(taskRoute,{...fresh,...changes},'after-withdrawal')
        assert.equal(find('apply'),undefined)
      }
      await show(taskRoute,{...fresh,priceMode:'MY_PRICE'},'after-withdrawal')
      assert.equal(get('apply').label,'Prijavite se za zadatak')
      await show(taskRoute,fresh,'after-withdrawal')
      assert.equal(get('apply').label,'Pošaljite ponudu')
      assert.equal(find('apply-form'),undefined)
      await press('apply')
      assert.equal(get('apply-offer').value,'')
      assert.equal(get('apply-note').value,'')
      assert.equal(get('apply-send').disabled,true)
      await act(async()=>get('apply-offer').onChangeText!('4500'))
      assert.equal(writes.length,start)
      await press('apply-send')
      assert.deepEqual(writes.slice(start),['applications.apply'])
      assert.deepEqual(submissions,[{taskId:id,taskVersion:7,capacity:'PRIVATE',covers:1,
        currency:'RSD',amount:450000,minimum:450000,basis:'TOTAL',note:undefined}])
      assert.equal(transitions.at(-1),'replace /prijava/fresh')
    })
    await context.test('ponuda za više ljudi je zbir za celu ekipu',async()=>{
      await show(job,task,'offer')
      await press('apply')
      assert.equal(get('apply-offer').label,'Ukupan iznos ponude')
      await press('apply-plus')
      assert.equal(get('apply-offer').label,'Ukupan iznos za celu ekipu')
      await act(async()=>get('apply-offer').onChangeText!('3800'))
      assert.match(copy(),/Jedan dogovor važi za celu ekipu/)
      await press('apply-minus')
      assert.equal(get('apply-offer').label,'Ukupan iznos ponude')
      assert.doesNotMatch(copy(),/celu ekipu/)
    })
    await context.test('odustajanje od otkazivanja vraća opcije bez izmene',async()=>{
      await show(job,{...task,mine:true},'cancel')
      await press('detail-more')
      await press('task-cancel')
      assert.equal(get('task-options').title,'Otkazujete zadatak?')
      assert.equal(get('task-back').label,'Nazad')
      assert.equal(get('task-confirm').label,'Otkažite zadatak')
      assert.match(copy(),/ne možete poništiti/)
      await press('task-back')
      assert.ok(get('task-cancel'))
      assert.equal(find('task-confirm'),undefined)
      assert.deepEqual(writes,[])
    })
    await context.test('otvaranje u istoriji prati datum sklapanja čak i kad je zahtev počeo pre ponoći',async()=>{
      const agreedAt='2026-12-24T23:00:01Z'
      const detail={id,task,version:1,owner:true,state:'ACTIVE',agreedAt,reviews:[],
        events:[{kind:'SELECTED',mine:true,at:'2026-12-24T22:59:58Z'},{kind:'SUBMITTED',mine:false,at:'2026-12-25T09:00:00Z'}]}
      await show(agreement,detail,'active')
      const history=[...nodes].find(n=>n.label==='Tok dogovora')
      assert.ok(history?.onPress)
      await act(async()=>{history.onPress!()})
      assert.ok(copy().includes(region.formatDateTime(agreedAt,task.zone,'sr-Latn')))
      assert.ok(copy().includes(region.formatDateTime(detail.events[1]!.at,task.zone,'sr-Latn')))
      assert.ok(!copy().includes(region.formatDateTime(detail.events[0]!.at,task.zone,'sr-Latn')))
    })
    await context.test('aktivni dogovor razdvaja profil, izjavu izvršioca i lični raspored',async()=>{
      const person={id:taskId,name:'Ime izvršioca sa veoma dugim prezimenom',rating:null}
      const detail={id,task:{...task,timeKind:'FLEXIBLE',startsAt:null},person,version:1,events:[],reviews:[],
        owner:true,state:'ACTIVE',capacity:'PRIVATE',covers:2,amount:1000000,currency:'RSD',basis:'TOTAL'}
      for (const [width,fontScale] of [[360,1],[412,1],[320,2]] as const) {
        Object.assign(display,{width,fontScale})
        await show(agreement,detail,'active')
        assert.doesNotMatch(copy(),/Dogovoreno|Vaša izjava|Zakon o zaštiti potrošača|Lični unos u rasporedu/)
        assert.ok(copy().includes(person.name))
        assert.match(copy(),/2 osobe/)
        assert.match(copy(),/Privatno lice/)
        const schedule=get('agreement-schedule')
        assert.equal(schedule.accessibilityLabel,'Fleksibilno, Lični unos u rasporedu')
        assert.ok((schedule.style?.minHeight??0)>=44 && (schedule.style?.minWidth??0)>=44)
        assert.equal(get('provider-info').accessibilityLabel,'Nastupa kao · Privatno lice')
        const prior=route.length
        await press('provider-info')
        assert.equal(route.length,prior)
        assert.equal(get('provider-info').accessibilityState?.expanded,true)
        assert.match(copy(),/Zakon o zaštiti potrošača/)
        await press('provider-info')
        assert.doesNotMatch(copy(),/Zakon o zaštiti potrošača/)
        await press('agreement-schedule')
        assert.equal(route.at(-1),'/raspored?agreementId='+id)
        await show(agreement,{...detail,owner:false},'active')
        assert.equal(get('provider-info').accessibilityLabel,'Vi · Privatno lice')
        assert.match(copy(),/Vi · Privatno lice/)
        assert.ok(get('step-submit'))
      }
      await show(agreement,{...detail,person:null},'active')
      assert.match(copy(),/Kontakt nije dostupan/)
      assert.match(copy(),/Nastupa kao · Privatno lice/)
      await press('provider-info')
      assert.match(copy(),/Zakon o zaštiti potrošača/)
      await show(agreement,{...detail,capacity:'BUSINESS'},'active')
      assert.equal(get('provider-info').accessibilityLabel,'Nastupa kao · Trgovac')
      assert.doesNotMatch(copy(),/imate prava potrošača/)
      await press('provider-info')
      assert.match(copy(),/imate prava potrošača/)
      assert.match(copy(),/Ime i poslovni kontakt trgovca/)
      await show(agreement,{...detail,capacity:'BUSINESS',owner:false,person:null},'active')
      assert.match(copy(),/Kontakt nije dostupan/)
      assert.equal(get('provider-info').accessibilityLabel,'Vi · Trgovac')
      assert.equal(get('provider-info').accessibilityState?.expanded,false)
      await press('provider-info')
      assert.match(copy(),/sami mu dostavite podatke/)
      assert.doesNotMatch(copy(),/imate prava potrošača/)
      await show(agreement,{...detail,capacity:null},'active')
      assert.match(copy(),/Svojstvo nije potvrđeno/)
      assert.doesNotMatch(copy(),/Privatno lice|Trgovac/)
      assert.equal(find('provider-info'),undefined)
      await show(agreement,{...detail,restricted:true,person:null},'active')
      assert.equal(find('provider-disclosure'),undefined)
      assert.doesNotMatch(copy(),/Privatno lice|Trgovac|Vaša izjava/)
      assert.ok(get('agreement-schedule'))
      for (const [state,text] of [['CANCELLED','Prekinuto'],['DONE','Završeno'],['CANCEL_PENDING','Predlog prekida']] as const) {
        await show(agreement,{...detail,state,cancelUntil:task.startsAt},'state')
        assert.ok(copy().includes(text))
        assert.equal(!!find('agreement-schedule'),state==='CANCEL_PENDING')
      }
      assert.match(copy(),/Rok za odgovor je/)
      assert.ok([...nodes].some(n=>n.label==='Tok dogovora'))
    })
    await context.test('predlog jasno razdvaja ko odgovara i do kada, bez ponavljanja i promene dozvola',async()=>{
      const detail={id,task,state:'CANCEL_PENDING',version:1,cancelUntil:task.startsAt,reviews:[],
        events:[{kind:'CANCEL_PROPOSED',detail:'Dogovoreni termin mi se promenio.'}]}
      const due='Rok za odgovor je '+region.formatDateTime(task.startsAt,task.zone,'sr-Latn')
      const headings=(text:string)=>[...nodes].filter(n=>n.children===text && n.accessibilityRole==='header')
      for (const owner of [true,false]) for (const cancelByMe of [true,false]) {
        await show(agreement,{...detail,owner,cancelByMe},'proposal'+owner+cancelByMe)
        const label=cancelByMe?'Poslali ste predlog prekida':'Odgovorite na predlog prekida'
        assert.equal(headings(label).length,1)
        assert.equal(copy().split(due).length,2)
        assert.match(copy(),/Dogovoreni termin mi se promenio/)
        assert.doesNotMatch(copy(),/Čeka se odgovor na vaš predlog|Druga strana predlaže prekid saradnje/)
        assert.equal(!!find('step-accept'),!cancelByMe)
        assert.equal(!!find('step-decline'),!cancelByMe)
        await press('detail-more')
        assert.equal(!!find('step-retract'),cancelByMe)
      }
      await show(agreement,{...detail,owner:true,cancelByMe:false,restricted:true,events:[]},'limited')
      assert.ok(!find('step-accept') && find('step-decline'))
      await show(agreement,{...detail,owner:false,cancelByMe:null},'unknown')
      assert.equal(headings('Predlog prekida').length,1)
      assert.deepEqual(writes,[])
    })
    await context.test('obe strane vide vrste prekida pre izbora, a meni i dalje otvara potvrdu direktno',async()=>{
      const detail={id,task,events:[],reviews:[],version:1,state:'ACTIVE'}
      for (const owner of [true,false]) for (const step of ['propose','cancel']) {
        const row={...detail,owner}
        const key='ending-'+owner+step
        await show(agreement,row,key)
        const entry=get('agreement-ending')
        assert.equal(entry.label,'Prekid dogovora')
        assert.equal(entry.detail,'Sporazumni ili jednostrani')
        await press('agreement-ending')
        assert.equal(get('ending-propose').label,'Sporazumni prekid')
        assert.equal(get('ending-cancel').label,'Jednostrani prekid')
        assert.equal(find('agreement-form'),undefined)
        await act(async()=>get('ending-options').onClose!())
        assert.equal(find('ending-options'),undefined)
        await press('agreement-ending')
        await press('ending-'+step)
        const form=get('agreement-form')
        assert.equal(form.label,step==='propose'?'Predložite prekid':'Prekinite saradnju')
        assert.equal(form.disabled,step==='cancel')
        assert.equal(find('ending-options'),undefined)
        await act(async()=>form.onClose!())
        await press('detail-more')
        await press('step-'+step)
        assert.equal(get('agreement-form').label,form.label)
        assert.equal(find('ending-options'),undefined)
        await show(agreement,{...row,version:2},key)
        assert.equal(find('agreement-form'),undefined)
      }
      assert.deepEqual(writes,[])
    })
    await context.test('prekid prati dozvoljene radnje i ne prenosi otvoren izbor na novu verziju',async()=>{
      const detail={id,task,events:[],reviews:[],version:1,owner:true,state:'PROBLEM'}
      await show(agreement,detail,'refresh')
      await press('agreement-ending')
      await show(agreement,{...detail,version:2},'refresh')
      assert.equal(find('ending-options'),undefined)
      for (const [state,owner,restricted] of [
        ['ACTIVE',true,true],['AWAITING',false,false],['CANCEL_PENDING',true,false],
        ['AWAITING',true,false],['DONE',false,false],['CANCELLED',true,false],
      ] as const) {
        await show(agreement,{...detail,state,owner,restricted,cancelUntil:task.startsAt},state+owner)
        if (state==='CANCEL_PENDING') {get('step-accept');get('step-decline')}
        if (state==='DONE'||state==='CANCELLED'||(state==='AWAITING'&&owner)) {
          assert.equal(find('agreement-ending'),undefined)
          continue
        }
        assert.equal(get('agreement-ending').label,'Jednostrani prekid')
        await press('agreement-ending')
        assert.equal(find('ending-options'),undefined)
        assert.equal(get('agreement-form').label,'Prekinite saradnju')
        assert.equal(get('agreement-form').disabled,true)
      }
      assert.deepEqual(writes,[])
    })
    await context.test('posle primedbe nema automatskog završetka, obe strane mogu do podrške',async()=>{
      const detail={id,task:{...task,timeKind:'FIXED_WINDOW'},version:1,events:[],reviews:[],owner:false,state:'AWAITING',dueAt:null}
      await show(agreement,detail,'resubmitted')
      assert.match(copy(),/nema automatskog završetka/)
      assert.equal(get('agreement-schedule').accessibilityLabel,region.formatDateTime(task.startsAt,task.zone,'sr-Latn')+', Lični unos u rasporedu')
      await press('agreement-problem-help')
      assert.deepEqual(target(),{kind:'AGREEMENT',fields:{agreementId:id},topic:'SERVICE'})
      await press('agreement-schedule')
      assert.equal(route.at(-1),'/raspored?agreementId='+id)
      await show(agreement,{...detail,owner:true},'review')
      assert.match(copy(),/samo vi možete potvrditi/)
      await press('agreement-problem-help')
      await show(agreement,{...detail,state:'PROBLEM'},'problem')
      assert.ok(get('agreement-problem-help'))
      await show(agreement,{...detail,dueAt:task.startsAt},'first')
      assert.match(copy(),/Ako do tada nema primedbe/)
      assert.equal(find('agreement-problem-help'),undefined)
    })
    await context.test('objašnjenje da pregled ne potvrđuje uplatu prethodi iznosima',async()=>{
      const totals=[{currency:'RSD',minor:123400,count:2,hourlyCount:1}]
      await show(earnings,{totals,items:[]},'earnings')
      assert.match(copy(),/Predloženi iznosi Pregled dogovora ne potvrđuje uplatu\. Vidljivo samo vama Završeni dogovori/)
      assert.match(copy(),/1\.?234 RSD .*Po satu/)
      assert.equal(copy().match(/ne potvrđuje uplatu/g)?.length,1)
    })
    await context.test('oba datuma imaju svoj naslov, istek sprečava i zakašnjeli dodir',async()=>{
      const date='2027-01-05'
      const item={zone:task.zone}
      let draft:drafts.Draft={timed:true,start:{date,time:'09:16'},end:{date,time:'09:30'},reminder:15,note:''}
      const render=(value:object=item)=>act(async()=>{
        root.render(h(fields,{item:value,draft,disabled:false,onChange:(next:drafts.Draft)=>{draft=next}}))
      })
      await render()
      await press('schedule-date')
      assert.equal(get('pick-date').title,'Datum početka')
      await act(async()=>get('pick-date').onClose!())
      await press('schedule-end-date')
      assert.equal(get('pick-date').title,'Datum završetka')
      await act(async()=>get('pick-date').onClose!())
      assert.equal(get('schedule-remind-0').disabled,false)
      assert.equal(get('schedule-remind-15').disabled,false)
      assert.equal(get('schedule-remind-60').disabled,true)
      assert.equal(get('schedule-remind-1440').disabled,true)
      const stale=get('schedule-remind-15').onPress!
      await act(async()=>{
        listeners.forEach(fn=>fn('background'))
        context.mock.timers.tick(60_000)
        listeners.forEach(fn=>fn('active'))
      })
      assert.equal(get('schedule-remind-15').disabled,true)
      assert.match(copy(),/Vreme podsetnika je prošlo/)
      await press('schedule-remind-0')
      assert.equal(draft.reminder,0)
      await act(async()=>stale())
      assert.equal(draft.reminder,0)
      await render()
      await act(async()=>context.mock.timers.tick(15*60_000))
      assert.equal(get('schedule-remind-0').disabled,true)
      assert.equal(get('schedule-remind').disabled,false)
      await act(async()=>get('schedule-remind').onChange!(false))
      await render()
      assert.equal(draft.reminder,null)
      assert.equal(get('schedule-remind').disabled,true)
      const entry={remindAt:'2027-01-05T08:01:00Z',processedAt:'2027-01-05T08:01:01Z',notifiedAt:null}
      draft={...draft,reminder:15}
      await render({...item,entry})
      assert.match(copy(),/Podsetnik je preskočen/)
      assert.doesNotMatch(copy(),/Vreme podsetnika je prošlo/)
      assert.equal(get('schedule-remind-15').disabled,true)
      assert.equal(get('schedule-remind-60').disabled,true)
      await act(async()=>get('schedule-remind').onChange!(false))
      await render({...item,entry})
      assert.equal(get('schedule-remind').disabled,true)
      draft={...draft,reminder:null,start:{date,time:''}}
      await render()
      assert.equal(get('schedule-remind').disabled,false)
      await act(async()=>get('schedule-remind').onChange!(true))
      assert.equal(draft.reminder,0)
      preferences.reminders=false
      await render({...item,entry})
      assert.equal(get('schedule-remind-15').disabled,true)
      assert.equal(get('schedule-remind').disabled,false)
    })
    await context.test('ponovno otvaranje prikazuje popunu mesta i stvarni rok ako postoji',async()=>{
      const closed={...task,mine:true,state:'CLOSED'}
      await show(job,closed,'unlimited')
      await press('detail-more')
      await press('task-reopen')
      assert.match(copy(),/do popune mesta\./)
      assert.match(copy(),/Ranije prijave ostaju zatvorene\./)
      assert.doesNotMatch(copy(),/najkasnije/)
      await show(job,{...closed,closesAt:task.startsAt},'finite')
      await press('detail-more')
      await press('task-reopen')
      assert.ok(copy().includes(region.formatDateTime(task.startsAt,task.zone,'sr-Latn',true)))
      assert.match(copy(),/najkasnije/)
      const stale=get('task-confirm').onPress!
      await act(async()=>context.mock.timers.tick(Date.parse(task.startsAt)-Date.now()))
      assert.equal(find('task-confirm'),undefined)
      await act(async()=>stale())
      assert.deepEqual(writes,[])
    })
    await context.test('vlasnik menja odeljak bez dupliranja istog zadatka i bez preskakanja drugog ulaza',async()=>{
      const detail={id,task:{...task,id:taskId},taskId,version:1,events:[],reviews:[],owner:true,state:'AWAITING',dueAt:null}
      await show(agreement,detail,'owner-tabs')
      await press('detail-applications')
      assert.deepEqual(transitions.splice(0),['dismissTo /zadatak/'+taskId+'?tab=applications'])
      previous={name:'zadatak/[id]',params:{id}}
      await press('detail-overview')
      previous={name:'obavestenja',params:{id:taskId}}
      await press('detail-agreements')
      assert.deepEqual(transitions.splice(0),['replace /zadatak/'+taskId+'?tab=overview','replace /zadatak/'+taskId+'?tab=agreements'])
      await show(agreement,{...detail,owner:false},'worker-tabs')
      await press('detail-overview')
      assert.deepEqual(transitions,[])
    })
    await context.test('samo avatar otvara red, a kartica Prijave sve prijave bez starog fokusa',async()=>{
      const draw = () => show(taskRoute,{...task,mine:true},'owner-task')
      params={id,tab:'queue'}
      await draw()
      assert.ok(get('queue'))
      await press('detail-overview')
      await draw()
      assert.equal(find('queue'),undefined)
      await press('detail-applications')
      await draw()
      assert.ok(get('all'))
      params={id,tab:'applications',applicationId:'a'}
      await draw()
      assert.ok(get('one'))
      await press('detail-overview')
      await draw()
      assert.equal(params.applicationId,undefined)
      params={id,tab:'applications'}
      await draw()
      assert.ok(get('all'))
    })
  } finally {
    await act(async()=>root.unmount())
    assert.equal(listeners.size,0)
  }
})
