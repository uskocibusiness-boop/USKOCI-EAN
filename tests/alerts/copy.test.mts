import assert from 'node:assert/strict'
import test from 'node:test'
import { alertCopy } from '../../supabase/functions/_shared/alert-copy.ts'
import { envelope } from '../../supabase/functions/push/transport.ts'

const fields = {
  title:'Krečenje stana', amount:750000, currency:'RSD', basis:'TOTAL', byAgreement:false,
  place:'Kragujevac', bid:7654321, actorName:'Private', note:'Hidden', body:'Secret',
}
const locked = (cue:string) => alertCopy({ ...fields,cue },'sr-Latn','PLACE')
const inbox = (cue:string) => alertCopy({ ...fields,cue },'sr-Latn','PLACE',true)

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

test('sensitive decisions have only a neutral category outside the signed-in inbox', () => {
  for (const cue of ['DECLINED','PROBLEM','CANCEL_PROPOSED','CANCEL_ACCEPTED','CANCELLED',
    'CANCEL_DECLINED','CANCEL_EXPIRED','CANCEL_RETRACTED']) {
    assert.deepEqual(locked(cue),{
      headline:cue === 'DECLINED' ? 'Novosti o prijavi' : 'Novosti o dogovoru',detail:'',
    })
    assert.notEqual(inbox(cue).headline,locked(cue).headline)
    assert.equal(inbox(cue).detail,'Krečenje stana · Kragujevac')
  }
  assert.equal(inbox('PROBLEM').headline,'Druga strana je prijavila problem')
  assert.equal(inbox('SUBMITTED').headline,'Izvršilac je prijavio završetak')
  assert.equal(inbox('CONFIRMED').headline,'Autor zadatka je potvrdio završetak')
  assert.equal(inbox('APPLICATION').headline,'Stigla vam je prijava')
  assert.equal(inbox('OFFER').headline,'Stigla vam je ponuda')
  assert.equal(inbox('SELECTION').headline,'Izabrani ste za zadatak')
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
