import assert from 'node:assert/strict'
import test from 'node:test'
import { cyrillic } from '../../supabase/functions/_shared/moderation/normalize.ts'
import { rsBelgrade, rsCities } from '../../supabase/functions/_shared/places/administration.ts'
import { rsSettlements } from '../../supabase/functions/_shared/places/settlements.ts'
import {
  municipalityChoices, resolveTerritory, territoryById, territoryChoices,
} from '../../supabase/functions/_shared/places/territories.ts'

const match = (fields: Record<string,string>) => resolveTerritory('RS',{ country_code:'rs', ...fields })

test('each registered Serbian settlement resolves under its municipality, with or without a city, in both scripts', () => {
  let count = 0
  for (const [code,municipality,,packed] of rsSettlements) {
    const mapped = rsBelgrade.get(code)
    const unit = territoryById(mapped ? 'gn:' + mapped : 'rs:o:' + code,'RS')!
    const parent = territoryById(unit.parentId!,'RS')!
    const city = parent.kind === 'PLACE' ? parent.name : municipality
    for (const row of packed.split('|')) {
      const code = Number(row.slice(0,6))
      const name = row.slice(7)
      const listed = rsCities.get(code)
      const expected = listed ? 'gn:' + listed : 'rs:n:' + code
      for (const script of [(text:string) => text,cyrillic]) {
        const fields = { municipality:script('Opština ' + municipality), village:script(name) }
        const label = fields.village + ', ' + fields.municipality
        assert.equal(match(fields),expected,label)
        assert.equal(match({ ...fields, city:script(city) }),expected,label)
        assert.equal(match({ ...fields, city:script('Grad ' + city) }),expected,label)
        if (municipality.includes(' (')) {
          const short = script('Opština ' + municipality.split(' (')[0])
          assert.equal(match({ ...fields, municipality:short }),expected,short + ', ' + fields.village)
        }
      }
      count++
    }
  }
  assert.equal(count,4719)
})

test('ambiguous and contradictory structured names do not select an arbitrary settlement', () => {
  assert.equal(match({ municipality:'Opština Palilula (Beograd)' }),'gn:865964')
  assert.equal(match({ municipality:'Opština Palilula (Niš)' }),'rs:o:71323')
  assert.equal(match({ municipality:'Opština Palilula' }),'country:RS')
  assert.equal(match({ village:'Veliko Selo' }),'country:RS')
  assert.equal(match({ municipality:'Palilula', hamlet:'Veliko Selo' }),'rs:n:704873')
  assert.equal(match({ municipality:'Палилула', town:'Kovilovo' }),'rs:n:704890')
  assert.equal(match({ municipality:'Palilula', village:'Lalinac' }),'rs:n:729264')
  assert.equal(match({ municipality:'Palilula (Beograd)', city:'Niš', village:'Veliko Selo' }),'country:RS')
  assert.equal(match({ municipality:'Palilula', city:'Niš', village:'Veliko Selo' }),'country:RS')
  assert.equal(match({ city:'Beograd', village:'Dren' }),'gn:792680')
  assert.equal(match({ municipality:'Lazarevac', village:'Dren' }),'rs:n:704024')
  assert.equal(match({ municipality:'Obrenovac', village:'Dren' }),'rs:n:704644')
  assert.equal(municipalityChoices('Palilula','RS').length,2)
  assert.equal(territoryChoices('Palilula','RS',true)[0]?.id,'gn:865964')
})

test('a registered village can share its label with its administration or start with Grad', () => {
  assert.equal(match({ municipality:'Opština Grocka' }),'gn:790132')
  assert.equal(match({ municipality:'Opština Grocka', town:'Grocka' }),'rs:n:703737')
  assert.equal(match({ municipality:'Ćićevac', village:'Grad Stalać' }),'rs:n:744247')
  assert.equal(match({ municipality:'Ćićevac', village:'Stalać' }),'rs:n:744301')
  assert.equal(match({ city:'Grad Novi Sad' }),'rs:o:89010')
  assert.equal(match({ municipality:'Grad Novi Sad', town:'Град Нови Сад' }),'rs:o:89010')
  assert.equal(match({ city:'Grad Novi Sad', town:'Futog' }),'rs:n:802883')
})

test('an unknown hamlet cannot hide a known settlement or replace it with the anchor city', () => {
  const hamlet='Nezavedeni zaseok'
  assert.equal(match({hamlet,town:'Futog',city:'Grad Novi Sad'}),'rs:n:802883')
  assert.equal(match({hamlet,village:'Буковац',municipality:'Град Нови Сад'}),'rs:n:802760')
  assert.equal(match({hamlet,village:'Veliko Selo',municipality:'Palilula',city:'Beograd'}),'rs:n:704873')
  assert.equal(match({hamlet,village:'Bukovac'}),'country:RS')
  assert.equal(match({hamlet,city:'Novi Sad',suburb:'Detelinara'}),'rs:o:89010')
  assert.equal(match({hamlet,town:'Futog',municipality:'Subotica'}),'country:RS')
  assert.equal(match({hamlet,village:'Futog',town:'Novi Sad',city:'Grad Novi Sad'}),'rs:n:802883')
  assert.equal(match({hamlet,village:'Futog',town:'Veternik',city:'Grad Novi Sad'}),'country:RS')
  assert.equal(match({hamlet:'Futog',village:'Futog',city:'Novi Sad'}),'rs:n:802883')
  assert.equal(match({hamlet:'Futog',town:'Veternik',city:'Grad Novi Sad'}),'country:RS')
  assert.equal(match({hamlet:'Bukovac',town:'Futog',city:'Grad Novi Sad'}),'country:RS')
})
