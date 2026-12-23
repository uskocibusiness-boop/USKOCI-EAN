import assert from 'node:assert/strict'
import test from 'node:test'
import { cyrillic } from '../../supabase/functions/_shared/moderation/normalize.ts'
import { territory } from '../../supabase/functions/_shared/interview/coverage.ts'
import { rsCities } from '../../supabase/functions/_shared/places/administration.ts'
import { processGeo } from '../../supabase/functions/_shared/places/geo.ts'
import { searchKey } from '../../supabase/functions/_shared/places/names.ts'
import { rsSettlements } from '../../supabase/functions/_shared/places/settlements.ts'
import { allTerritories, qualifiedSettlement, resolveTerritory } from '../../supabase/functions/_shared/places/territories.ts'

const village={country_code:'rs',village:'Bukovac',municipality:'Novi Sad',road:'Ogledna',house_number:'9'}
async function search(text:string,fields:Record<string,unknown>[],feature?:{class:string;display_name:string}) {
  const steps:string[]=[]
  let calls=0,territoryId:unknown
  const result=await processGeo({mode:'SEARCH',inline:true,confirm:true,text},async(phase,args)=>{
    steps.push(phase)
    if (phase==='BEGIN') return {market:'RS',language:'sr-Latn'}
    territoryId=args.territoryId
    return {resolutionId:'00000000-0000-4000-8000-000000000001',placeId:'gn:3194360'}
  },{token:'fixture',enabled:'enabled',transport:async url=>{
    calls++
    assert.equal(url.searchParams.get('q'),text)
    return Response.json(fields.map(address=>({lat:45.25,lon:19.84,display_name:'Ogledna, Srbija',address,...feature})))
  }})
  assert.ok('candidates' in result)
  assert.equal(calls,1)
  assert.deepEqual(steps,result.verified?['BEGIN','RESOLVE']:['BEGIN'])
  return {territoryId,point:result.verified}
}

test('an address, settlement, municipality and optional country identify the same territory as the work profile',async()=>{
  for (const query of ['Ogledna 9, Bukovac, Novi Sad','Ogledna 9, Bukovac (Novi Sad)',
      'Огледна 9, Буковац, Нови Сад, Србија','Ogledna 9, Bukovac, Opština Novi Sad']) {
    const {point,territoryId}=await search(query,[village])
    assert.equal(territoryId,'rs:n:802760',query)
    assert.equal(point?.city,'Bukovac')
    assert.equal(point?.privateLabel,'Ogledna 9')
    assert.ok(point && !('confirmed' in point))
  }
  const other={...village,municipality:'Despotovac'}
  for (const [query,fields] of [
    ['Ogledna 9, Bukovac, Novi Sad',[other]],
    ['Ogledna, Bukovac, Novi Sad',[{...village,municipality:null}]],
    ['Ogledna 9, Bukovac, Nepoznato',[village]],
    ['Ogledna 9, ulaz B, Novi Sad',[village]],
    ['Ogledna 9, Bukovac, Novi Sad, Hrvatska',[village]],
    ['Ogledna 9, Bukovac, Novi Sad',[village,other]],
    ['Ogledna 9, Bukovac',[{...village,municipality:null}]],
    ['Ogledna 9, Bukovac, Novi Sad',[{...village,house_number:'9a'}]],
  ] as const) assert.equal((await search(query,[...fields])).point,undefined,query)
})

test('a unique street must agree without a number; distinguish an actual nearby landmark from a road mismatch',async()=>{
  const road={country_code:'rs',city:'Novi Sad',road:'Ogledna'}
  const other={...road,road:'Druga'}
  const poi={...other,shop:'ТЦ Плави круг'}
  for (const [query,fields] of [
    ['Улица Огледна, Нови Сад',[road]],
    ['Ogledna, Novi Sad',[{...road,road:'Улица Огледна'}]],
    ['Plavi krug, Novi Sad',[poi]],
    ['TC Plavi krug, Novi Sad',[{...poi,shop:'Plavi krug'}]],
    ['Ogledna 8a, Novi Sad',[{...road,house_number:'8а'}]],
    ['Ogledna 9, Detelinara, Novi Sad',[{...road,suburb:'Детелинара',house_number:'9'}]],
  ] as const) assert.ok((await search(query,[...fields])).point,query)
  for (const [query,fields] of [
    ['Ogledna, Novi Sad',[other]],
    ['Ulica Ogledna, Novi Sad',[{...other,shop:'Ogledna'}]],
    ['Ogledna, Novi Sad',[road,other]],
    ['Ogledna, Novi Sad',[poi]],
    ['Krugova, Novi Sad',[poi]],
    ['Ogledna, Kikinda',[road]],
    ['Ogledna 8č, Novi Sad',[{...road,house_number:'8ć'}]],
    ['Ogledna 9, Detelinara, Novi Sad',[{...road,suburb:'Drugo naselje',house_number:'9'}]],
  ] as const) assert.equal((await search(query,[...fields])).point,undefined,query)
})

test('all RS settlement IDs agree across coverage and provider sides, including nested municipal names and homonyms',()=>{
  for (const label of ['NS, Novi Sad','KG, Kragujevac','Indija, Inđija','Bukovac, Novi Sad?']) {
    assert.equal(qualifiedSettlement(label),undefined,label)
    assert.equal(territory(label,'RS'),undefined,label)
  }
  const ids=new Set<string>()
  const names=new Map<string,Set<string>>()
  for (const [_,municipality,,list] of rsSettlements) for (const row of list.split('|')) {
    const code=Number(row.slice(0,6))
    const expected=rsCities.has(code)?'gn:'+rsCities.get(code):'rs:n:'+code
    const village=row.slice(7),key=searchKey(village)
    if (!names.has(key)) names.set(key,new Set())
    names.get(key)!.add(expected)
    for (const label of [village+', '+municipality,cyrillic(village+', '+municipality)]) {
      assert.equal(qualifiedSettlement(label)?.id,expected,label)
      assert.equal(territory(label,'RS')?.id,expected,label)
    }
    assert.equal(resolveTerritory('RS',{country_code:'rs',village,municipality}),expected)
    ids.add(expected)
  }
  const all=allTerritories().filter(t=>t.kind==='PLACE' && t.market==='RS')
  for (const t of all) if (!ids.has(t.id)) {
    assert.equal(territory(t.name,'RS')?.id,t.id)
    assert.equal(resolveTerritory('RS',{country_code:'rs',city:t.name}),t.id)
    ids.add(t.id)
  }
  assert.equal(ids.size,all.length)
  const homonyms=[...names.values()].filter(v=>v.size>1)
  assert.equal(homonyms.length,422)
  assert.equal(homonyms.reduce((n,m)=>n+m.size,0),1096)
})

test('numbers in full names, abbreviations and structured landmarks never override an explicit house number',async()=>{
  const street={country_code:'rs',city:'Novi Sad',road:'Ogledna'}
  for (const [label,address] of [
    ['Hala 3',{...street,building:'Хала 3'}],
    ['Terminal 2',{...street,aeroway:'Terminal 2'}],
    ['SPC',{...street,leisure:'СПЦ Спортска дворана'}],
    ['Bulevar 12',{...street,road:'Bulevar 12'}],
    ['7. jula',{...street,road:'7. jula'}],
    ['7. jula 17',{...street,road:'7. jula',house_number:'17'}],
  ] as const) assert.ok((await search(label+', Novi Sad',[address])).point,label)
  const shop={class:'shop',display_name:'Plavi krug, Ogledna'}
  assert.ok((await search('Plavi krug, Novi Sad',[street],shop)).point)
  for (const [label,address] of [
    ['Hala 3',{...street,building:'Hala 4'}],
    ['Hala 3',{...street,building:'Hala 3',door:'C'}],
    ['Terminal 2',{...street,aeroway:'Terminal 22'}],
    ['Ogledna 9',{...street,house_number:'8',shop:'Ogledna 9'}],
    ['Ogledna 9',{...street,shop:'Ogledna 9'}],
    ['Ogledna 9',{...street,road:'Druga'}],
    ['SPC',{...street,leisure:'ZSPC centar'}],
  ] as const) assert.equal((await search(label+', Novi Sad',[address],{class:'shop',display_name:label+', Novi Sad'})).point,undefined,label)
})
