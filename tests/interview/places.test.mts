import assert from 'node:assert/strict'
import test from 'node:test'
import { sources } from '../../supabase/functions/_shared/places/data.ts'
import { names } from '../../supabase/functions/_shared/places/names.ts'
import { readPlaces } from '../../supabase/functions/_shared/interview/details.ts'
import { runInterview, type InterviewResult } from '../../supabase/functions/_shared/interview/index.ts'

test('a map label, alternate script or case form supplies only a place hint, never coordinates', () => {
  for (const [id,market,name,,,alternate] of sources) {
    const canonical = market === 'MK' && alternate ? alternate : name
    const variants = [name, alternate, ...Object.values(names[id]?.labels ?? {}), ...names[id]?.aliases ?? []]
    for (const variant of variants) {
      if (variant) assert.deepEqual(readPlaces('u ' + variant), [canonical], variant)
    }
  }
  assert.deepEqual(readPlaces('Dostava iz Kotora u Petrovac na Moru.'), ['Kotor','Petrovac na Moru'])
  assert.deepEqual(readPlaces('iz Novog Pazara do savskog venca'), ['Novi Pazar','Savski venac'])
  assert.deepEqual(readPlaces('Në Shkup'), ['Skopje'])
  assert.deepEqual(readPlaces('у Крушевцу и Нишу'), ['Kruševac','Niš'])
  assert.deepEqual(readPlaces('u opštini voždovac'), ['Voždovac'])
})

test('ordinary adjectives, the weight unit and quantity modifiers do not move the task', () => {
  for (const text of [
    'Nisu potrebne merdevine.', 'Bar dve osobe.', 'Za bar 2 osobe.', 'Težina je 80 KG.',
    'Treba mi plav logo.', 'Visoko dva metra.', 'Pale se svetla.', 'Nacrt za bar.',
  ]) assert.deepEqual(readPlaces(text), [], text)
  assert.deepEqual(readPlaces('Radim u KG.'), ['Kragujevac'])
  assert.deepEqual(readPlaces('Od Bara do Budve.'), ['Bar','Budva'])
})

test('both interviews keep the map hint when a service and location use different scripts', async () => {
  const settings = {
    market: 'RS', currency: 'RSD', language: 'sr-Latn', timeZone: 'Europe/Belgrade', now: '2026-12-20T09:00:00Z',
  }
  let calls = 0
  const transport = async () => { calls++; throw Error('model disabled') }
  let job: InterviewResult = await runInterview({
    ...settings, role: 'NEED', text: 'Treba mi krečenje у Крушевцу sutra od 9 do 13, 5000 RSD ukupno.',
  }, transport)
  assert.equal(job.status,'READY')
  assert.deepEqual(job.facts.locations,['Kruševac'])
  job = await runInterview({
    ...settings, role: 'NEED', text: 'Ipak u Aranđelovcu umesto Kruševca.', facts: job.facts,
  }, transport)
  assert.deepEqual(job.facts.locations,['Aranđelovac'])
  const worker = await runInterview({
    ...settings, role: 'WORKER', text: 'Krečenje privatno na Савском венцу, 25 km.',
  }, transport)
  assert.equal(worker.status,'READY')
  assert.deepEqual(worker.facts.areas,['Savski venac'])
  assert.equal(calls,0)
})
