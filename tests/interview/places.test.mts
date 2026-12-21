import assert from 'node:assert/strict'
import test from 'node:test'
import { bindCoverage, coverageIssues } from '../../supabase/functions/_shared/interview/coverage.ts'
import { anchorFor } from '../../supabase/functions/_shared/places/anchor.ts'
import { sources } from '../../supabase/functions/_shared/places/data.ts'
import { names } from '../../supabase/functions/_shared/places/names.ts'

test('every published city label has the same identity in named and physical coverage', () => {
  for (const [id,market,name,,,alternate] of sources) {
    const canonical = market === 'MK' && alternate ? alternate : name
    for (const variant of [name,alternate,...Object.values(names[id]?.labels ?? {})]) {
      if (!variant) continue
      assert.deepEqual(bindCoverage(market,[variant]),{areas:[canonical],territoryIds:['gn:' + id]},variant)
      const pins = bindCoverage(market,[variant],12)
      assert.deepEqual(pins,{areas:[canonical],radiusKm:12},variant)
      assert.deepEqual(coverageIssues({market},{services:[],...pins}),[])
      assert.equal(anchorFor(canonical,market)?.placeId,'gn:' + id)
    }
    for (const alias of names[id]?.aliases ?? []) {
      assert.equal(anchorFor(alias,market)?.label,canonical,alias)
    }
  }
})

test('a registered case form can identify a place, but instructions and picker shortcuts cannot', () => {
  const forms = ['Novom Sadu','Крушевцу','Савском венцу']
  const areas = ['Novi Sad','Kruševac','Savski venac']
  assert.deepEqual(bindCoverage('RS',forms),{areas,territoryIds:['gn:3194360','gn:788975','gn:865958']})
  assert.deepEqual(bindCoverage('RS',forms,12),{areas,radiusKm:12})
  for (const label of ['u Novom Sadu','Ukloni Novi Sad','na Detelinari','Буковцу','Indija',
    'KG','NS','BG','80 KG','Novi Sad do 25 km','Beograd, Novi Sad','Niš/Beograd','Novi Sad.','Srbija osim Beograda']) {
    for (const km of [undefined,12]) {
      assert.throws(() => bindCoverage('RS',[label],km),{message:'INVALID_COVERAGE'},label)
    }
  }
  assert.deepEqual(bindCoverage('ME',['Bar','Budva','Petrovac na Moru']).areas,['Bar','Budva','Petrovac na Moru'])
  assert.throws(() => bindCoverage('ME',['Bar 2 osobe'],20),{message:'INVALID_COVERAGE'})
})

test('canonical names in either script preserve the ordered stops and never assign coordinates', () => {
  const selected = ['Крушевац','Aranđelovac','Савски венац','Нови Пазар']
  const areas = ['Kruševac','Aranđelovac','Savski venac','Novi Pazar']
  assert.deepEqual(bindCoverage('RS',selected,25),{areas,radiusKm:25})
  assert.deepEqual(bindCoverage('RS',selected),{
    areas,territoryIds:['gn:788975','gn:793111','gn:865958','gn:787595'],
  })
  assert.deepEqual(bindCoverage('RS',['Kragujevac','Крагујевац'],25),{
    areas:['Kragujevac','Kragujevac'],radiusKm:25,
  })
})
