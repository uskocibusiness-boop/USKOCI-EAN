import assert from 'node:assert/strict'
import test from 'node:test'
import { alertCopy } from '../../supabase/functions/_shared/alert-copy.ts'
import { envelope } from '../../supabase/functions/push/transport.ts'
import { inboxCopy } from '../../src/alerts/entry.ts'

const fields = {
  title:'Krečenje stana', amount:750000, currency:'RSD', basis:'TOTAL', byAgreement:false,
  place:'Kragujevac', bid:7654321, actorName:'Private', note:'Hidden', body:'Secret',
}
const locked = (cue:string) => alertCopy({ ...fields,cue },'sr-Latn','PLACE')
const inbox = (cue:string) => alertCopy({ ...fields,cue },'sr-Latn','PLACE',true)

test('a first support notice or request is not necessarily a reply in any language',()=>{
  const eventId='a2123456-4242-4444-9999-123456789012'
  const summary={...fields,cue:'SUPPORT'}
  const item={id:eventId,kind:'SUPPORT' as const,createdAt:'2026-12-18T13:00:00Z',read:false,count:1,unreadCount:1,summary}
  for (const [language,title] of [
    ['sr-Latn','Poruka podrške'],['sr-Cyrl','Порука подршке'],['bs','Poruka podrške'],['hr','Poruka podrške'],
    ['sl','Sporočilo podpore'],['mk','Порака од поддршката'],['sq','Mesazh nga mbështetja'],['en','Message from support'],
  ] as const) {
    const push=envelope({eventId,language,summary,preview:'PLACE',lease:'unused',priority:1,token:'fixture',ttl:30})
    assert.deepEqual([push.title,push.body,push.data],['USKOČI',title,{eventId}])
    assert.deepEqual(inboxCopy(item,language),{title,detail:'',partialUnread:0})
  }
})

test('only the public listing can show its advertised amount with a permitted task label', () => {
  for (const cue of ['TASK_MATCH','APPLICATION','QUESTION','ANSWER']) {
    const summary = { ...fields,cue }
    for (const preview of [undefined,'SUMMARY','unknown'] as const) {
      // @ts-expect-error Unknown levels may arrive from stale or malformed data.
      assert.equal(alertCopy(summary,'sr-Latn',preview).detail,'')
    }
    assert.equal(alertCopy(summary,'sr-Latn','TASK').detail,'Krečenje stana · 7.500 RSD ukupno')
    assert.equal(locked(cue).detail,'Krečenje stana · 7.500 RSD ukupno · Kragujevac')
    assert.equal(alertCopy({ ...summary,byAgreement:true },'sr-Latn','TASK').detail,'Krečenje stana · Traže se ponude')
    assert.equal(alertCopy({ ...summary,basis:'HOURLY' },'sr-Latn','TASK').detail,'Krečenje stana · 7.500 RSD po satu po osobi')
    assert.equal(alertCopy({ ...summary,basis:'PER_PERSON' },'sr-Cyrl','TASK').detail,'Krečenje stana · 7.500 RSD по особи')
    for (const title of [undefined,'',' -- ', 'Kontakt na Viber', 'Позовите Марка', 'Zovite me', 'Krečenje 30 m²']) {
      assert.equal(alertCopy({ ...summary,title },'sr-Latn','PLACE').detail,'')
    }
  }
})

test('question push and inbox copy ignore author metadata and the conversation',()=>{
  const eventId='a2123456-4242-4444-9999-123456789012'
  const item={id:eventId,kind:'QUESTION' as const,createdAt:'2026-12-18T13:00:00Z',read:false,count:1,unreadCount:1}
  const job={eventId,language:'sr-Latn',preview:'PLACE' as const,lease:'unused',priority:1,token:'fixture',ttl:30}
  for(const cue of ['QUESTION','ANSWER']) {
    const plain={cue,title:fields.title,place:fields.place}
    const summary={...plain,author:{name:'Hidden',avatarId:'Secret'},authorId:'Secret',
      actorName:'Private',question:'Sensitive',answer:'Sensitive',body:'Hidden'}
    const payload=envelope({...job,summary})
    assert.deepEqual(payload,envelope({...job,summary:plain}))
    assert.deepEqual(payload.data,{eventId})
    assert.deepEqual(inboxCopy({...item,summary},'sr-Latn'),inboxCopy({...item,summary:plain},'sr-Latn'))
  }
})

test('sensitive decisions have only a neutral category outside the signed-in inbox', () => {
  for (const cue of ['DECLINED','PROBLEM','CANCEL_PROPOSED','CANCEL_ACCEPTED','CANCELLED',
    'CANCEL_DECLINED','CANCEL_EXPIRED','CANCEL_RETRACTED']) {
    assert.deepEqual(locked(cue),{
      headline:cue === 'DECLINED' ? 'Proverite prijavu' : 'Proverite Dogovor',detail:'',
    })
    assert.notEqual(inbox(cue).headline,locked(cue).headline)
    assert.equal(inbox(cue).detail,'Krečenje stana · Kragujevac')
  }
  assert.equal(inbox('PROBLEM').headline,'Druga strana je prijavila problem')
  assert.equal(inbox('SUBMITTED').headline,'Izvršilac je prijavio završetak')
  assert.equal(inbox('CONFIRMED').headline,'Autor zadatka je potvrdio završetak')
  assert.equal(inbox('APPLICATION').headline,'Nova prijava za vaš zadatak')
  assert.equal(inbox('OFFER').headline,'Nova ponuda za vaš zadatak')
  assert.equal(inbox('SELECTION').headline,'Vaša prijava je izabrana')
  assert.equal(inbox('REVIEW').headline,'Objavljena je ocena saradnje')
})

test('only the signed-in inbox distinguishes application outcomes and unavailability',()=>{
  for (const [cue,description] of [
    ['WITHDRAWN','Korisnik je povukao prijavu za vaš zadatak'],
    ['TASK_UNAVAILABLE','Zadatak za koji ste se prijavili više nije dostupan'],
    ['APPLICATION_UNAVAILABLE','Jedna prijava za vaš zadatak više nije dostupna'],
    ['TASK_CANCELLED','Otkazan je zadatak za koji ste se prijavili'],
    ['DECLINED','Autor zadatka nije prihvatio vašu prijavu'],
  ] as const) {
    assert.deepEqual(inbox(cue),{headline:description,detail:'Krečenje stana · Kragujevac'})
    for(const preview of ['SUMMARY','TASK','PLACE'] as const) {
      const packet=envelope({summary:{...fields,cue},language:'sr-Latn',preview,eventId:'event',
        token:'fixture',lease:'fixture',priority:2,ttl:20})
      assert.equal(packet.title,'USKOČI')
      assert.equal(packet.body,'Proverite prijavu')
      assert.deepEqual(packet.data,{eventId:'event'})
    }
    assert.equal(alertCopy({...fields,cue},'sr-Cyrl','TASK').headline,'Проверите пријаву')
  }
})

test('a match shows the published budget only at the chosen level, never a private bid or an address',()=>{
  const job={eventId:'event',token:'fixture',lease:'fixture',priority:2,ttl:20,language:'sr-Latn',
    summary:{...fields,cue:'TASK_MATCH'}}
  assert.equal(envelope(job).body,'Novi zadatak za vašu uslugu')
  assert.equal(envelope({...job,preview:'TASK'}).body,'Krečenje stana · 7.500 RSD ukupno')
  assert.equal(envelope({...job,preview:'PLACE'}).body,'Krečenje stana · 7.500 RSD ukupno · Kragujevac')
  for (const title of ['Трећи спрат','Достава на Кеј','Dostava u Aleji','Javi se Viberom']) {
    const packet=envelope({...job,preview:'PLACE',summary:{...job.summary,title}})
    assert.equal(packet.body,'Novi zadatak za vašu uslugu')
  }
})

test('private conversations and decisions never turn the public price into a personal offer or fee', () => {
  for (const cue of ['MESSAGE','OFFER','SELECTION','AGREEMENT','SUBMITTED','CONFIRMED','AUTO_CONFIRMED','REVIEW','REMINDER']) {
    const summary = { ...fields,cue }
    assert.equal(locked(cue).detail,'Krečenje stana · Kragujevac')
    assert.equal(inbox(cue).detail,locked(cue).detail)
    assert.equal(alertCopy(summary,'sr-Latn','TASK').detail,fields.title)
    const eventId = 'a2123456-4242-4444-9999-123456789012'
    const payload = envelope({ summary,language:'sr-Latn',preview:'PLACE',eventId,lease:'unused',
      priority:1,token:'fixture',ttl:30 })
    assert.deepEqual(payload.data,{ eventId })
    assert.doesNotMatch(JSON.stringify(payload),/RSD|7654321|Private|Hidden|Secret/)
  }
  for (const cue of ['ACCOUNT','SUPPORT','NOTICE','unknown']) {
    assert.equal(inbox(cue).detail,'')
    assert.equal(locked(cue).detail,'')
  }
})
