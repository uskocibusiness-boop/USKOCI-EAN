import assert from 'node:assert/strict'
import test from 'node:test'
import { actionLabel, effectLabel, entryLabel, publicReasonLabel, statusLabel } from '../../src/support/copy.ts'
import { actions, publicReasons, type Detail, type Entry, type Summary } from '../../src/support/model.ts'
import { support } from '../../src/i18n/strings/support.ts'
import { caseStatus, decisionLines, eventTitle, labels, languages, replyTitle } from '../../web/rights/labels.mjs'

const entry: Entry = {
  id:'test', kind:'REQUEST', role:'AGENT', version:1, text:'Proba',
  mediaId:null, createdAt:'2026-12-01', outcome:null, reason:null,
}
const pending = {topic:'SERVICE',status:'WAITING',version:1} as const
const active = {targetKind:'TASK',basis:'SPAM',active:true,excerpt:null} as const
const options = {mine:true,canReply:true,canAppeal:false,canDecide:false,canClose:false}
const title = (key:string)=>key
const web = labels('sr-Latn')

test('the initial warning, generic support message and account restriction are not requests',()=>{
  for (const kind of ['WARN','SUSPEND','MESSAGE'] as const) {
    const initialNotice:Summary['initialNotice']={kind,version:1}
    const item = {...pending,initialNotice}
    const expected = kind==='WARN'?'Upozorenje podrške':kind==='SUSPEND'?'Obaveštenje o ograničenju naloga':'Poruka podrške'
    for(const mine of [true,false]) {
      assert.equal(statusLabel(item.status,mine,title,item),expected)
      assert.equal(entryLabel(entry,mine,title,item),expected)
    }
    assert.equal(caseStatus(item,web),expected)
    assert.equal(caseStatus({...item,version:undefined},web),expected)
    assert.equal(eventTitle(item,{...entry,position:1},web),expected)
    assert.equal(replyTitle(item,web),'Odgovorite')
    assert.deepEqual(actions(options),['reply'])
    assert.equal(actionLabel('reply',title),'Odgovorite')
  }
})

test('later requests and replies keep their own headings, including on earlier pages',()=>{
  const item = {...pending,version:3,initialNotice:{kind:'WARN',version:1}} as const
  assert.equal(statusLabel(item.status,true,title,item),'Potrebna je vaša dopuna')
  assert.equal(statusLabel(item.status,false,title,item),'Čeka se dopuna')
  assert.equal(entryLabel(entry,true,title,item),'Upozorenje podrške')
  assert.equal(entryLabel({...entry,version:3},true,title,item),'Podrška traži dopunu')
  assert.equal(caseStatus(item,web),web.WAITING)
  assert.equal(replyTitle(item,web),web.reply)
  assert.equal(eventTitle(item,{...entry,position:1},web),web.WARN)
  assert.equal(eventTitle(item,{...entry,position:3},web),web.request)
  const reply = {...item,status:'IN_REVIEW'} as const
  assert.equal(statusLabel(reply.status,true,title,reply),'U razmatranju')
  assert.equal(caseStatus(reply,web),web.IN_REVIEW)
  assert.equal(replyTitle(reply,web),web.respond)
  assert.equal(entryLabel({...entry,version:4,kind:'COMMENT',role:'OWNER'},true,title,reply),'Vi')
})

test('an older response without a marker cannot identify a warning or a restriction',()=>{
  assert.equal(statusLabel('WAITING',true,title,pending),'Poruka podrške')
  assert.equal(entryLabel({...entry,text:'WARN'},true,title,pending),'Poruka podrške')
  assert.equal(caseStatus(pending,web),web.supportMessage)
  assert.equal(eventTitle(pending,{...entry,position:1,text:'SUSPEND'},web),web.supportMessage)
  assert.equal(entryLabel({...entry,kind:'OPEN',role:'OWNER'},true,title,pending),'Predmet je otvoren')
  assert.equal(entryLabel(entry,true,title,{topic:'TECHNICAL'}),'Podrška traži dopunu')
  assert.equal(entryLabel({...entry,kind:'DECIDE',text:null},true,title,{topic:'SAFETY'}),'Odluka je doneta')
  assert.deepEqual(decisionLines(undefined,web),[])
  assert.deepEqual(decisionLines({...active,targetKind:'UNKNOWN',basis:'UNKNOWN'},web),[])
})

test('a separate decision without a body has a public explanation and independent appeal history',()=>{
  const item:Pick<Detail,'topic'|'notice'|'initialNotice'>={topic:'SAFETY',notice:active}
  const decision={...entry,kind:'DECIDE',text:null,outcome:'ACCEPTED'} as const
  assert.equal(entryLabel(decision,true,title,item),'Ograničenje je uvedeno.')
  assert.equal(eventTitle(item,{...decision,position:1},web),web.imposed)
  assert.deepEqual(decisionLines(active,web),[web.TASK,web.SPAM])
  assert.deepEqual(decisionLines({...active,active:false},web),[web.lifted,web.SPAM])
  for (const kind of ['WARN','SUSPEND'] as const) {
    const combined={...item,initialNotice:{kind,version:1}} as const
    assert.equal(entryLabel(decision,true,title,combined),web.imposed+' '+web[kind])
    assert.equal(eventTitle(combined,{...decision,position:1},web),web.imposed+' '+web[kind])
    assert.equal(entryLabel({...decision,version:4},true,title,combined),web.lifted)
    assert.equal(entryLabel({...decision,version:4,outcome:'REJECTED'},true,title,combined),'Ograničenje ostaje.')
    assert.equal(eventTitle(combined,{...decision,position:4},web),web.DECIDED)
    assert.equal(entryLabel({...entry,kind:'APPEAL',version:2,role:'OWNER'},true,title,combined),'Žalba je primljena')
  }
  assert.deepEqual(actions({...options,canReply:false,canAppeal:true}),['appeal'])
  assert.deepEqual(actions({...options,canReply:false}),[])
})

test('a content measure describes only its own effect alongside an account restriction',()=>{
  const suspended={...pending,initialNotice:{kind:'SUSPEND',version:1}} as const
  assert.equal(eventTitle(suspended,{...entry,position:1},web),web.SUSPEND)
  for (const [targetKind,text] of [['PERSON','Javni profil i fotografija se skrivaju.'],
    ['AGREEMENT','Kontakt se ograničava.']] as const) {
    const notice={...active,targetKind}
    assert.equal(effectLabel(targetKind,title),text)
    assert.deepEqual(decisionLines(notice,web),[text,web.SPAM])
  }
})

test('the standalone portal matches all public consequences and reasons in all eight languages',()=>{
  for (const lang of Object.keys(languages)) {
    const t=labels(lang)
    const translate=(key:string)=>lang==='sr-Latn'?key:
      support[key as keyof typeof support][lang as keyof typeof support['Odgovorite']]
    for (const kind of ['WARN','SUSPEND','MESSAGE'] as const) {
      const item={...pending,initialNotice:{kind,version:1}} as const
      assert.equal(statusLabel(item.status,true,translate,item),caseStatus(item,t))
      assert.equal(entryLabel(entry,true,translate,item),eventTitle(item,{...entry,position:1},t))
      assert.equal(actionLabel('reply',translate),replyTitle(item,t))
    }
    for (const targetKind of ['PERSON','TASK','QUESTION','ANSWER','MESSAGE','REVIEW','AGREEMENT'] as const) {
      for (const basis of publicReasons) {
        assert.deepEqual(decisionLines({targetKind,basis,active:true},t),
          [effectLabel(targetKind,translate),publicReasonLabel(basis,translate)])
      }
    }
  }
})
