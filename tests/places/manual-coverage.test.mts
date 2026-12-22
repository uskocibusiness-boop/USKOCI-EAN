import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import test from 'node:test'
import {associateCity,choicesFor,confirmPin,localLabel,movedPin,startingPin} from '../../src/interview/geo.ts'
import {municipalDistance,settlementById,settlementFor} from '../../src/interview/pick-area.ts'
import {placeById} from '../../src/places/index.ts'
import {rsMunicipalAnchors} from '../../src/places/rs-municipal-anchors.ts'
import {rsSettlementViews} from '../../src/places/rs-settlement-views.ts'
import {territoryName} from '../../src/places/territories.ts'
import {cyrillic} from '../../supabase/functions/_shared/moderation/normalize.ts'
import {rsCities} from '../../supabase/functions/_shared/places/administration.ts'
import {rsSettlements} from '../../supabase/functions/_shared/places/settlements.ts'
import {territoryById} from '../../supabase/functions/_shared/places/territories.ts'

test('the same 92 public anchors are installed on both sides and keep their area labels',()=>{
  const sql=readFileSync(new URL('../../supabase/migrations/20261222074800_manual_map_anchors.sql',import.meta.url),'utf8')
  const rows=[...sql.matchAll(/\('rs:o:(\d+)', 'RS', '([^']+)', ([\d.]+), ([\d.]+)\)/g)]
  assert.equal(rows.length,92)
  assert.deepEqual(rows.map(([,id,name,lat,lon])=>[Number(id),name,Number(lat),Number(lon)]),rsMunicipalAnchors)
  for (const [id,name,latitude,longitude] of rsMunicipalAnchors) {
    const key='rs:o:'+id
    const territory=territoryById(key,'RS')!
    assert.deepEqual(placeById(key),{id:key,name,market:'RS',kind:'municipality',latitude,longitude})
    assert.equal(territoryName(territory,'sr-Latn'),territory.name)
    assert.equal(territoryName(territory,'sr-Cyrl'),cyrillic(territory.name))
  }
})

test('every qualified RS settlement opens locally, requires a real pin and restores the chosen territory',()=>{
  const seen=new Set<string>()
  for (const [,town,,data] of rsSettlements) {
    for (const item of data.split('|')) {
      const [code,name]=item.split(':') as [string,string]
      assert.equal(seen.has(code),false,code)
      seen.add(code)
      const canonical=rsCities.get(Number(code))
      const id=canonical ? 'gn:'+canonical : 'rs:n:'+code
      const unit=territoryById(id,'RS')!
      for (const label of [name+', '+town,cyrillic(name+', '+town)]) {
        assert.equal(settlementFor(label,'RS')?.code,code,label)
        const view=startingPin(label,'RS',false,null)!
        assert.ok(view,label)
        assert.equal(view.provided,false,label)
        assert.equal(confirmPin(view,false,''),'CITY',label)
        assert.equal(movedPin(view,{...view.pin}),view,label)
        if (canonical) {
          assert.equal(view.place?.id,id,label)
          continue
        }
        assert.equal(view.settlement?.territoryId,id,label)
        assert.deepEqual([view.pin.latitude,view.pin.longitude],rsSettlementViews[code],label)
        assert.ok(municipalDistance(view.place!,view.pin)<74.95,label)
        assert.equal(startingPin(unit.name,'RS',false,null)?.settlement?.code,code,label)
        assert.equal(startingPin(cyrillic(unit.name),'RS',true,null)?.settlement?.code,code,label)
        const option=choicesFor(label,'RS',true).find(x=>x.settlement?.code===code)!
        assert.ok(option,label)
        const point={...view.pin,latitude:view.pin.latitude+0.0002}
        const chosen=movedPin(view,point)
        assert.equal(chosen.suggested?.code,code,label)
        assert.equal(confirmPin(chosen,false,''),'CITY',label)
        const result=confirmPin(associateCity(chosen,option.place,option.settlement),false,'')
        assert.ok(typeof result==='object',label)
        assert.equal(result.manualTerritoryId,id,label)
        assert.equal(result.latitude,point.latitude,label)
        assert.equal(settlementById(id,result.placeId)?.code,code,label)
        assert.equal(startingPin('', 'RS',false,result)?.settlement?.code,code,label)
      }
    }
  }
  assert.equal(rsSettlements.length,168)
  assert.equal(seen.size,4719)
  assert.equal(Object.keys(rsSettlementViews).length,seen.size)
})

test('homonyms, nested official names and street-like fragments do not silently pick a different place',()=>{
  assert.equal(startingPin('Bukovac','RS',false,null),null)
  assert.deepEqual(choicesFor('Буковац','RS',true).map(c=>localLabel(c,'sr-Latn')).sort(),
    ['Bukovac, Despotovac','Bukovac, Mionica','Bukovac, Novi Sad','Bukovac, Preševo'])
  assert.equal(settlementFor('Улица 17, Крупањ','RS'),null)
  assert.equal(settlementFor('Bukovac (Novi Sad','RS'),null)
  assert.equal(settlementFor('Bukovac, Novi Sad)','RS'),null)
  assert.equal(settlementFor('Grad Stalać, Ćićevac','RS')?.name,'Grad Stalać')
  assert.equal(settlementFor('Велико Село (Палилула (Београд))','RS')?.municipality,'Palilula (Beograd)')
  assert.equal(settlementFor('Буковац, Нови Сад, Република Србија','RS')?.code,'802760')
  assert.equal(settlementFor('Futog','ME'),null)
})
