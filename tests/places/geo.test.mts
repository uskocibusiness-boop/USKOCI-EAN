import assert from 'node:assert/strict'
import test from 'node:test'
import { parseGeo, processGeo } from '../../supabase/functions/_shared/places/geo.ts'
import { GeoFault, type GeoTransport } from '../../supabase/functions/_shared/places/geo-provider.ts'

const token = 'synthetic-unit-test-only'
const search = {mode:'SEARCH',confirm:true,text:'Primer ulica 9, 21000 Novi Sad'}
const reverse = {mode:'REVERSE',confirm:true,latitude:45.26,longitude:19.82}
const account = {market:'RS',language:'sr-Latn'}
const receipt = {resolutionId:'11111111-2222-4333-8444-555555555555',placeId:'gn:3194360'}
const hit = {
  place_id:'opaque-not-stable',lat:'45.2601',lon:'19.821',display_name:'Primer ulica 9, Detelinara, Novi Sad, Srbija',
  address:{country_code:'rs',city:'Novi Sad',suburb:'Detelinara',road:'Primer ulica',house_number:'9'},
}

function harness(transport: GeoTransport, context: unknown = account, saved: unknown = receipt) {
  const calls: Array<[string,Record<string,unknown>]> = []
  const requests: Array<[URL,RequestInit]> = []
  async function run(body: unknown, overrides?: { enabled?: string; token?: string; signal?: AbortSignal }) {
    return processGeo(body,async (step,args) => {
      calls.push([step,args])
      return step === 'BEGIN' ? context : saved
    },{
      token,enabled:'enabled',...overrides,
      transport:(url,init) => {
        requests.push([url,init])
        return transport(url,init)
      },
    })
  }
  return {calls,requests,run}
}

function fault(code: string) {
  return (error: unknown) => {
    assert.ok(error instanceof GeoFault)
    assert.equal(error.code,code)
    assert.equal(error.message,code)
    assert.ok(!String(error.stack).includes(token))
    return true
  }
}

test('only the two explicitly confirmed forms are accepted before any network or quota request', async () => {
  const once = harness(async () => Response.json([hit]))
  for (const body of [
    null,[],{}, {...search,confirm:'true'},{...search,confirm:false},{...search,confirm:undefined},
    {...search,countryCode:'RS'},{...search,language:'hr'},{...reverse,placeId:'gn:3194360'},
    {...reverse,market:'RS'},{...reverse,latitude:'45'},{...reverse,longitude:NaN},
    {...reverse,latitude:-90.01},{...reverse,longitude:180.01},{...reverse,latitude:null},
    ...['','  ','ab','a'.repeat(201),'Novi\nSad','ime@example.invalid','It\u200bem','<a>','123456',
      'www.example.invalid','https://example.invalid/a','000-000-0000','Lozinka: tajna']
      .map(text => ({...search,text})),
  ]) {
    assert.equal(parseGeo(body),null,JSON.stringify(body))
    await assert.rejects(once.run(body),fault('INVALID_INPUT'))
  }
  for (const settings of [
    {enabled:undefined},{enabled:'true'},{token:''},{token:undefined},{token:'unsafe\nkey'},
    {token:'x'.repeat(4097)},{signal:AbortSignal.abort()},
  ]) await assert.rejects(once.run(search,settings),fault('GEO_RETRY'))
  assert.deepEqual(once.calls,[])
  assert.deepEqual(once.requests,[])
  assert.deepEqual(parseGeo({...search,text:'  Нова   Детелинара '}),{mode:'SEARCH',text:'Нова Детелинара'})
  assert.deepEqual(parseGeo({...reverse,latitude:90,longitude:-180}),{mode:'REVERSE',latitude:90,longitude:-180})
})

test('permission, market and language are resolved before a provider gets any private information', async () => {
  let outgoing = 0
  const denial = new Error('simulated quota refusal')
  await assert.rejects(processGeo(reverse,async () => { throw denial },{
    enabled:'enabled',token,
    transport:async () => { outgoing++; return Response.json(hit) },
  }),err => err === denial)
  assert.equal(outgoing,0)
  for (const untrusted of [null,{}, {...account,market:'XK'},{...account,language:'sr&key=anything'}]) {
    const ref = harness(async () => Response.json(hit),untrusted)
    await assert.rejects(ref.run(reverse),fault('GEO_RETRY'))
    assert.deepEqual(ref.calls,[['BEGIN',{mode:'REVERSE'}]])
    assert.equal(ref.requests.length,0)
  }
})

test('search sends a single restricted EU request and returns at most five private choices without provider IDs', async () => {
  const other = {...hit,address:{...hit.address,country_code:'me'}}
  const ref = harness(async () => Response.json([other,hit,{...hit,place_id:'second-provider-id'},
    {...hit,lat:'46.1',lon:20.1,display_name:'Primer drugog rezultata'}, {...hit,lat:'0x23'}]))
  const result = await ref.run(search)
  assert.deepEqual(result,{candidates:[
    {label:hit.display_name,latitude:45.2601,longitude:19.821},
    {label:'Primer drugog rezultata',latitude:46.1,longitude:20.1},
  ]})
  assert.deepEqual(ref.calls,[['BEGIN',{mode:'SEARCH'}]])
  assert.equal(ref.requests.length,1)
  const [url,init] = ref.requests[0]!
  assert.equal(url.origin,'https://eu1.locationiq.com')
  assert.equal(url.pathname,'/v1/search')
  assert.deepEqual(Object.fromEntries(url.searchParams),{
    key:token,format:'json',addressdetails:'1','accept-language':'sr-Latn,sr',limit:'5',countrycodes:'rs',q:search.text,
  })
  assert.deepEqual(init.headers,{Accept:'application/json'})
  assert.equal(init.method,'GET')
  assert.equal(init.body,undefined)
  assert.equal(init.redirect,'error')
  assert.equal(init.cache,'no-store')
  assert.equal(init.referrerPolicy,'no-referrer')
  assert.equal(init.credentials,'omit')
})

test('a reverse result uses the original pin and structured locality, never a guessed neighborhood or street', async () => {
  const ref = harness(async () => Response.json({...hit,address:{
    ...hit.address,city:'Нови Сад',suburb:'Детелинара',neighbourhood:'Нова Детелинара',
  }}))
  const result = await ref.run(reverse)
  const publicPlace = {latitude:45.26,longitude:19.82,city:'Нови Сад',area:'Нова Детелинара'}
  assert.deepEqual(result,{...receipt,...publicPlace,label:hit.display_name})
  assert.deepEqual(ref.calls,[
    ['BEGIN',{mode:'REVERSE'}],
    ['RESOLVE',{...publicPlace,market:'RS',placeId:'gn:3194360',territoryId:'gn:3194360'}],
  ])
  assert.equal(ref.requests.length,1)
  const [url] = ref.requests[0]!
  assert.equal(url.origin,'https://eu1.locationiq.com')
  assert.equal(url.pathname,'/v1/reverse')
  assert.deepEqual(Object.fromEntries(url.searchParams),{
    key:token,format:'json',addressdetails:'1','accept-language':'sr-Latn,sr',lat:'45.26',lon:'19.82',zoom:'18',
  })
  for (const disallowed of ['Primer ulica',hit.place_id,hit.display_name,token,'country_code','house_number']) {
    assert.ok(!JSON.stringify(ref.calls).includes(disallowed))
  }
})

test('the village is preserved separately from its market anchor, and unconfirmed street data stays private', async () => {
  const address = {country_code:'rs',city:'Grad Novi Sad',village:'Futog',suburb:'Futog',
    neighbourhood:'Primer ulica',road:'Primer ulica',quarter:'Ulica Primera 21'}
  const ref = harness(async () => Response.json({...hit,address}))
  assert.deepEqual(await ref.run(reverse),{...receipt,latitude:45.26,longitude:19.82,label:hit.display_name,city:'Futog',area:null})
  assert.deepEqual(ref.calls.at(-1),['RESOLVE',{
    market:'RS',latitude:45.26,longitude:19.82,city:'Futog',area:null,placeId:null,territoryId:'rs:n:802883',
  }])
  const unknown = harness(async () => Response.json({...hit,address:{country_code:'rs',village:'Probno mesto'}}))
  await unknown.run(reverse)
  assert.equal(unknown.calls.at(-1)?.[1].territoryId,'country:RS')
  assert.equal(unknown.calls.at(-1)?.[1].placeId,null)
})

test('a registered village beginning with Grad keeps its name in house matching and reverse lookup',async()=>{
  for (const [village,territoryId,wrong] of [
    ['Grad Stalać','rs:n:744247','Stalać'],
    ['Град Сталаћ','rs:n:744247','Stalać'],
    ['Stalać','rs:n:744301','Grad Stalać'],
  ] as const) {
    const address={country_code:'rs',municipality:'Opština Ćićevac',village,
      road:'Primer ulica',house_number:'9',suburb:'Primer ulica'}
    const row={...hit,address,display_name:'Primer ulica 9, '+village+', Srbija'}
    const lookup=harness(async()=>Response.json([row]))
    const text='Primer ulica 9, '+(wrong==='Stalać' ? 'Grad Stalać' : 'Stalać')
    const result=await lookup.run({...search,text,inline:true})
    assert.ok('candidates' in result && result.verified)
    assert.equal(result.verified.city,village)
    assert.equal(result.verified.area,null)
    assert.equal(lookup.calls[1]?.[1].territoryId,territoryId)
    assert.equal(lookup.requests.length,1)

    const other=harness(async()=>Response.json([row]))
    const mismatch=await other.run({...search,text:'Primer ulica 9, '+wrong,inline:true})
    assert.ok('candidates' in mismatch && !mismatch.verified)
    assert.deepEqual(other.calls,[['BEGIN',{mode:'SEARCH'}]])

    const moved=harness(async()=>Response.json(row))
    const selected=await moved.run(reverse)
    assert.ok('resolutionId' in selected)
    assert.equal(selected.city,village)
    assert.equal(selected.area,null)
    assert.deepEqual(moved.calls[1],['RESOLVE',{market:'RS',latitude:reverse.latitude,longitude:reverse.longitude,
      placeId:null,territoryId,city:village,area:null}])
  }
  const admin=harness(async()=>Response.json({...hit,address:{country_code:'rs',city:'Grad Novi Sad'}}))
  await admin.run(reverse)
  assert.equal(admin.calls[1]?.[1].city,'Novi Sad')
  assert.equal(admin.calls[1]?.[1].territoryId,'rs:o:89010')
  const road=harness(async()=>Response.json({...hit,address:{country_code:'rs',road:'Grad Stalać',village:'Grad Stalać'}}))
  await assert.rejects(road.run(reverse),fault('GEO_UNRESOLVED'))
  assert.deepEqual(road.calls,[['BEGIN',{mode:'REVERSE'}]])
})

test('foreign, empty or insufficiently structured responses are never stored or reused', async () => {
  for (const payload of [
    {...hit,address:{country_code:'rs',road:'Primer ulica',suburb:'Detelinara'}},
    {...hit,address:{...hit.address,city:'Ulica Primera 25'}},
    {...hit,address:{...hit.address,country_code:'xk'}},{...hit,address:{...hit.address,state:'Kosovo'}},
    {...hit,address:{city:'Novi Sad'}},{...hit,display_name:'too\nmany lines'},
    {...hit,display_name:token},{...hit,lat:'0xFF'},{...hit,lat:'e7'},{...hit,lon:181},
    {...hit,lat:true},{...hit,lat:''},null,[],{},
  ]) {
    const ref = harness(async () => Response.json(payload))
    await assert.rejects(ref.run(reverse),fault('GEO_UNRESOLVED'))
    assert.equal(ref.calls.length,1)
  }
  await assert.rejects(harness(async () => Response.json([])).run(search),fault('GEO_UNRESOLVED'))
  await assert.rejects(harness(async () => Response.json(Array(6).fill(hit))).run(search),fault('GEO_RETRY'))
  for (const saved of [{...receipt,placeId:'gn:3186886'},{...receipt,resolutionId:'fake'},null]) {
    const ref = harness(async () => Response.json(hit),account,saved)
    await assert.rejects(ref.run(reverse),fault('GEO_RETRY'))
  }
})

test('timeouts, provider errors, redirects, malformed and oversized bodies have bounded, non-sensitive outcomes', async () => {
  const failures: Array<[GeoTransport,string]> = [
    [async () => Response.json({error:'Unable to geocode'},{status:404}),'GEO_UNRESOLVED'],
    [async () => Response.json({error:'wrong endpoint'},{status:404}),'GEO_RETRY'],
    [async () => new Response(null,{status:429}),'RATE_LIMITED'],
    [async () => new Response(token,{status:401}),'GEO_RETRY'],
    [async () => Response.redirect('https://example.invalid'),'GEO_RETRY'],
    [async () => Response.json(hit,{headers:{'Content-Length':'200000'}}),'GEO_RETRY'],
    [async () => Response.json({...hit,unrelated:'x'.repeat(131_072)}),'GEO_RETRY'],
    [async () => new Response('<html>'),'GEO_RETRY'],
    [async () => new Response('{',{headers:{'Content-Type':'application/json'}}),'GEO_RETRY'],
    [async () => new Response(new Uint8Array([255]),{headers:{'Content-Type':'application/json'}}),'GEO_RETRY'],
    [async url => { throw Error('transport failed for ' + url.href) },'GEO_RETRY'],
  ]
  for (const [transport,code] of failures) {
    const ref = harness(transport)
    await assert.rejects(ref.run(reverse),fault(code))
    assert.equal(ref.calls.length,1)
    assert.equal(ref.requests.length,1)
  }
})

test('cancelling during a pending response stream cancels the reader and prevents a resolution', async () => {
  const controller = new AbortController()
  let cancelled = false
  const ref = harness(async () => new Response(new ReadableStream<Uint8Array>({
    pull() { setTimeout(() => controller.abort(),5) },
    cancel() { cancelled = true },
  }),{headers:{'Content-Type':'application/json'}}))
  await assert.rejects(ref.run(reverse,{signal:controller.signal}),fault('GEO_RETRY'))
  assert.ok(cancelled)
  assert.equal(ref.requests[0]?.[1].signal?.aborted,true)
  assert.deepEqual(ref.calls,[['BEGIN',{mode:'REVERSE'}]])
})

test('the inline map reuses one unambiguous hit, stores only a private street and keeps the public fields coarse', async () => {
  const ref = harness(async () => Response.json([hit]))
  const value = await ref.run({...search,inline:true})
  assert.equal(ref.requests.length,1)
  assert.ok('candidates' in value && value.verified)
  assert.equal(value.verified.privateLabel,'Primer ulica 9')
  assert.equal(value.verified.city,'Novi Sad')
  assert.equal(value.verified.area,'Detelinara')
  assert.equal(ref.calls[1]?.[1].privateLabel,'Primer ulica 9')
  assert.equal(ref.calls[1]?.[1].latitude,45.2601)
  assert.equal(JSON.stringify(ref.calls).includes(hit.display_name),false)
  assert.equal(JSON.stringify(ref.calls).includes(search.text),false)
  const moved = harness(async () => Response.json({...hit,address:{...hit.address,
    road:'Ulica Izmišljena',house_number:'10a',suburb:'Grbavica'}}))
  const changed = await moved.run({...reverse,inline:true})
  assert.ok('resolutionId' in changed)
  assert.equal(changed.privateLabel,'Ulica Izmišljena 10a')
  assert.equal(changed.area,'Grbavica')
  assert.equal(changed.latitude,reverse.latitude)
  assert.equal(changed.longitude,reverse.longitude)
})

test('no automatic choice among different addresses and no forwarding of malicious address metadata', async () => {
  const ref = harness(async () => Response.json([hit,{...hit,lat:45.27}]))
  const result = await ref.run({...search,inline:true})
  assert.ok('candidates' in result)
  assert.equal(result.candidates.length,2)
  assert.equal(result.verified,undefined)
  assert.equal(ref.calls.length,1)
  for(const road of ['<script>',token,'ime@example.org','+381 60 000 0000']) {
    const other = harness(async () => Response.json({...hit,address:{...hit.address,road}}))
    const reading = await other.run({...reverse,inline:true})
    assert.ok('resolutionId' in reading)
    assert.equal(reading.privateLabel,undefined)
    assert.equal(other.calls.at(-1)?.[1].privateLabel,undefined)
  }
  await assert.rejects(ref.run({...reverse,inline:true,confirm:false}),fault('INVALID_INPUT'))
})

test('a whole neighbourhood or city centres a search but never issues an address receipt',async()=>{
  const area={country_code:'rs',city:'Novi Sad',suburb:'Detelinara'}
  for (const source of [
    {...hit,address:area},
    {...hit,address:area,class:'place',type:'suburb'},
    {...hit,address:area,class:'shop',display_name:'Нови Сад, Србија'},
    {...hit,address:area,addresstype:'city'},
    {...hit,class:'boundary',type:'administrative'},
    {...hit,type:'neighbourhood'},
  ]) {
    const ref=harness(async()=>Response.json([source]))
    const result=await ref.run({...search,inline:true})
    assert.ok('candidates' in result && result.areaOnly && !result.verified)
    assert.equal(result.candidates.length,1)
    assert.equal(ref.requests.length,1)
    assert.deepEqual(ref.calls,[['BEGIN',{mode:'SEARCH'}]])
  }
  const manual=harness(async()=>Response.json({...hit,address:area,type:'suburb'}))
  const selected=await manual.run({...reverse,inline:true})
  assert.ok('resolutionId' in selected)
  assert.equal(selected.latitude,reverse.latitude)
  assert.equal(selected.longitude,reverse.longitude)
})

test('private shop and building names stay out of public neighborhoods, full labels and unsafe metadata',async()=>{
  for (const kind of ['shop','building']) {
    const address={country_code:'rs',city:'Novi Sad',[kind]:'Galerija Proleće',suburb:'Галерија Пролеће'}
    const ref=harness(async()=>Response.json([{...hit,class:kind,address}]))
    const result=await ref.run({...search,text:'Galerija Proleće, Novi Sad',inline:true})
    assert.ok('candidates' in result && result.verified)
    assert.equal(result.verified.privateLabel,'Galerija Proleće')
    assert.equal(result.verified.area,null)
    assert.equal(ref.calls[1]?.[1].privateLabel,'Galerija Proleće')
    assert.equal(ref.calls[1]?.[1].area,null)
    assert.ok(!JSON.stringify(ref.calls).includes(hit.display_name))
    assert.equal(ref.requests.length,1)
    for (const name of ['<a>',token,'ime@example.org','+381 60 000 0000']) {
      const rejected=harness(async()=>Response.json({...hit,class:kind,address:{...address,[kind]:name}}))
      const moved=await rejected.run({...reverse,inline:true})
      assert.ok('resolutionId' in moved)
      assert.equal(moved.privateLabel,undefined)
      assert.equal(moved.latitude,reverse.latitude)
    }
  }
})

test('an explicit town in a manual landmark search rules out a disjoint city, never a moved pin',async()=>{
  const poi={...hit,class:'shop',type:'mall',display_name:'Primer galerije, Beograd, Srbija',
    lat:44.81,lon:20.46,address:{country_code:'rs',city:'Beograd',shop:'Primer galerije'}}
  for (const [text,rejected] of [
    ['Primer galerije, Novi Sad',true],['Primer galerije, Нови Сад, Србија',true],
    ['Primer galerije, 21000 Novi Sad',true],['Primer galerije, Beograd',false],
    ['Primer galerije',false],['Primer galerije, Novi Beograd',false],
    ['Primer galerije, Subotica',true],['Primer galerije, Zaseok',false],
  ] as const){
    const ref=harness(async()=>Response.json([poi]),account,{...receipt,placeId:'gn:792680'})
    const found=await ref.run({...search,inline:true,text})
    assert.ok('candidates' in found)
    assert.equal(!!found.verified,!rejected,text)
    assert.equal(ref.calls.length,rejected?1:2,text)
  }
  const manual=harness(async()=>Response.json(poi),account,{...receipt,placeId:'gn:792680'})
  const chosen=await manual.run({...reverse,inline:true,latitude:44.82,longitude:20.47})
  assert.ok('resolutionId' in chosen)
  assert.equal(chosen.latitude,44.82)
  assert.equal(chosen.longitude,20.47)
})

test('landmarks use administrative evidence without guessing which namesake was meant',async()=>{
  for (const [town,fields,accepted] of [
    ['Subotica',{city:'Novi Sad'},false],
    ['Суботица',{city:'Ниш'},false],
    ['Subotica',{city:'Subotica',state_district:'Severnobački okrug'},true],
    ['Subotica',{city:'Grad Subotica',town:'Palić'},true],
    ['Subotica',{city:'Koceljeva'},true],
    ['Novi Sad',{city:'Subotica'},false],
    ['Leskovac',{city:'Zaječar'},true],
    ['Loznica',{city:'Valjevo'},true],
    ['Palilula',{city:'Niš'},true],
    ['Zemun',{city:'Niš'},false],
    ['Zemun',{city:'Beograd'},true],
    ['Čukarica',{city:'Novi Sad'},false],
    ['Temerin',{city:'Niš'},false],
    ['Vlasotince',{city:'Novi Sad'},false],
    ['Temerin',{village:'Bački Jarak',municipality:'Opština Temerin'},true],
    ['Stari Grad',{city:'Novi Sad',suburb:'Стари град'},true],
    ['Zemunu',{city:'Niš',neighbourhood:'Земун'},true],
    ['Zemun',{city:'Niš',quarter:'Drugi kvart'},false],
    ['Zemun',{city:'Niš',road:'Zemun'},false],
    ['Koceljeva',{city:'Niš',neighbourhood:'Drugi kraj',quarter:'Koceljeva'},true],
    ['Duvanište',{city:'Niš'},true], // Also a village in a different municipality.
    ['Banjica',{city:'Beograd',neighbourhood:'Banjica'},true],
    ['Bukovac',{city:'Novi Sad'},true],
    ['Bela Crkva',{city:'Novi Sad'},false], // Neither registered branch nor an explicit district.
    ['Bela Crkva',{city:'Novi Sad',suburb:'Бела Црква'},true],
    ['Bela Crkva',{city:'Krupanj'},true],
    ['Bela Crkva',{city:'Bela Crkva',municipality:'Opština Bela Crkva'},true],
    ['Aleksandrovac',{city:'Požarevac'},false],
    ['Aleksandrovac',{city:'Požarevac',road:'Aleksandrovac'},false],
    ['Александровац',{city:'Požarevac',quarter:'Aleksandrovac'},true],
    ['Aleksandrovac',{city:'Vranje'},true],
    ['Aleksandrovac',{city:'Negotin'},true],
    ['Aleksandrovac',{city:'Babušnica'},true],
    ['Aleksandrovac',{city:'Žabari'},true],
    ['Aleksandrovac',{town:'Aleksandrovac',municipality:'Opština Aleksandrovac'},true],
    ['Kula',{city:'Malo Crniće'},true],
    ['Kula',{town:'Crvenka',municipality:'Opština Kula'},true],
    ['Kula',{village:'Salakovac',municipality:'Opština Malo Crniće'},false],
    ['Kula',{city:'Kovin'},false],
    ['Palilula',{city:'Beograd'},true],
    ['Palilula',{city:'Svrljig'},true],
    ['Palilula',{city:'Sombor'},false],
    ['Sopot',{city:'Pirot'},true],
    ['Zaseok',{city:'Beograd'},true],
    ['Subotica',{town:'Zamišljeni zaseok',municipality:'Grad Subotica'},true],
    ['Subotica',{town:'Zamišljeni zaseok',municipality:'Grad Novi Sad'},false],
    ['Leskovac',{city:'Beograd'},true],
    ['Leskovac',{city:'Beograd',city_district:'Lazarevac'},true],
    ['Leskovac',{city:'Beograd',city_district:'Čukarica'},false],
    ['Leskovac',{town:'Zamišljeni zaseok',region:'Vojvodina'},false],
  ] as const) {
    const address={country_code:'rs',amenity:'Pozornica Jaspis',...fields}
    const ref=harness(async()=>Response.json([{...hit,class:'amenity',address}]))
    const found=await ref.run({...search,text:'Pozornica Jaspis, '+town,inline:true})
    assert.ok('candidates' in found)
    assert.equal(!!found.verified,accepted,JSON.stringify(fields))
    assert.equal(ref.calls.length,accepted?2:1)
    assert.equal(ref.requests.length,1)
  }
})

test('a named landmark stays a single automatically marked point, without a second provider lookup',async()=>{
  const poi={...hit,class:'leisure',type:'sports_centre',
    address:{country_code:'rs',city:'Novi Sad',leisure:'Sportski centar'}}
  const ref=harness(async()=>Response.json([poi]))
  const result=await ref.run({...search,text:'Sportski centar, Novi Sad',inline:true})
  assert.ok('candidates' in result && result.verified && !result.areaOnly)
  assert.equal(result.verified.privateLabel,'Sportski centar')
  assert.equal(ref.requests.length,1)
  assert.equal(ref.calls.length,2)
})

test('an unnumbered landmark needs matching evidence even when the provider supplies no road',async()=>{
  const local={country_code:'rs',city:'Novi Sad'}
  for(const [query,kind,name,match] of [
    ['Promenada','shop','ТЦ Променада',true],
    ['Crkva Imena Marijinog','amenity','Црква Имена Маријиног',true],
    ['Katedrala','amenity','Crkva Imena Marijinog',false],
    ['SPENS','shop','TC Promenada',false],
    ['SPENS','leisure','СПЕНС',true],
    ['Ulica Promenada','shop','Promenada',false],
    ['Telep','building','Hala 3',false],
  ] as const){
    const poi={...hit,class:kind,display_name:name+', Novi Sad',address:{...local,[kind]:name}}
    const ref=harness(async()=>Response.json([poi]))
    const result=await ref.run({...search,inline:true,text:query+', Novi Sad'})
    assert.ok('candidates' in result)
    assert.equal(!!result.verified,match,query+' / '+name)
    assert.equal(ref.requests.length,1)
    assert.equal(ref.calls.length,match?2:1)
    if(match) assert.equal(result.verified?.privateLabel,name)
    const manual=harness(async()=>Response.json(poi))
    const chosen=await manual.run({...reverse,inline:true})
    assert.ok('resolutionId' in chosen && chosen.latitude===reverse.latitude,'an explicit pin retains its position')
  }
})

test('the full and abbreviated shopping centre prefix refer to the same named result, not to another mall',async()=>{
  for(const [query,name,match] of [
    ['Tržni centar Promenada','ТЦ Променада',true],
    ['ТЦ Променада','Tržni centar Promenada',true],
    ['Tržni centar Promenada','TC Drugo mesto',false],
    ['Тржни центар Променада','TC Promenada sever',false],
    ['Tržni centar Promenada','Promenadica',false],
  ] as const) {
    const address={...hit.address,shop:name}
    const ref=harness(async()=>Response.json([{...hit,class:'shop',type:'mall',address}]))
    const text=query+', Novi Sad'
    const result=await ref.run({...search,text,inline:true})
    assert.ok('candidates' in result)
    assert.equal(!!result.verified,match,query+' / '+name)
    assert.equal(ref.requests.length,1)
    assert.equal(ref.requests[0]![0].searchParams.get('q'),text)
  }
})

const addressSearch={mode:'SEARCH',inline:true,confirm:true,text:'Bulevar proleća 81, Novi Sad'}
const building={...hit,class:'place',type:'house',display_name:'81, Bulevar proleća, Novi Sad, Srbija',
  address:{...hit.address,road:'Bulevar proleća',house_number:'81'}}
const shop={...building,class:'shop',type:'bakery',lat:'45.260172',
  display_name:'Primer pekare, 81, Булевар пролећа, Нови Сад, Србија',
  address:{...building.address,road:'Булевар пролећа',city:'Нови Сад',shop:'Primer pekare'}}

test('one building and its shop eight metres apart give one proposed address, never a confirmed pin',async()=>{
  for (const rows of [[shop,building],[building,shop]]) {
    for (const text of [addressSearch.text,'Булевар пролећа 81, Нови Сад, Србија']) {
      const ref=harness(async()=>Response.json(rows))
      const result=await ref.run({...addressSearch,text})
      assert.ok('candidates' in result && result.verified)
      assert.deepEqual(result.candidates,[{latitude:45.2601,longitude:19.821,label:building.display_name}])
      assert.equal(result.verified.privateLabel,'Bulevar proleća 81')
      assert.equal(result.verified.latitude,45.2601)
      assert.equal('confirmed' in result.verified,false)
      assert.equal(ref.requests.length,1)
      assert.deepEqual(ref.calls.map(([step])=>step),['BEGIN','RESOLVE'])
      assert.equal(JSON.stringify(ref.calls).includes(shop.display_name),false)
    }
  }
  const general=harness(async()=>Response.json([shop,building]))
  const found=await general.run({...search,text:addressSearch.text})
  assert.ok('candidates' in found && !found.verified && found.candidates.length===2)
  assert.deepEqual(general.calls,[['BEGIN',{mode:'SEARCH'}]])
})

test('a nearby bare road cannot hide one exact address or stand in for a missing number',async()=>{
  const road={...hit,class:'highway',addresstype:'road',lat:shop.lat,display_name:'Bulevar proleća, Novi Sad',
    address:{country_code:'rs',city:'Novi Sad',road:'Булевар пролећа'}}
  for(const rows of [[building,road],[road,building],[road,shop,building]]) {
    const ref=harness(async()=>Response.json(rows))
    const result=await ref.run(addressSearch)
    assert.ok('candidates' in result && result.verified && result.candidates.length===1)
    assert.equal(result.verified.latitude,Number(building.lat))
    assert.equal(result.verified.privateLabel,'Bulevar proleća 81')
    assert.equal('confirmed' in result.verified,false)
    assert.equal(ref.requests.length,1)
    assert.equal(ref.calls.length,2)
  }
  for(const rows of [[road],[road,shop],[building,{...road,lat:'45.28'}],
    [building,{...road,class:'shop'}],[building,{...road,addresstype:'entrance'}],
    [building,{...road,display_name:'83, Bulevar proleća, Novi Sad'}],
    [building,{...road,address:{...road.address,house_number:'81a'}}],
    [building,{...road,address:{...road.address,shop:'Drugo mesto'}}],
    [building,{...road,address:{...road.address,city:'Beograd'}}],
    [building,{...road,address:{...road.address,road:'Druga ulica'}}]]) {
    const ref=harness(async()=>Response.json(rows))
    const result=await ref.run(addressSearch)
    assert.ok('candidates' in result && !result.verified)
    assert.equal(ref.calls.length,1)
  }
  const manual=harness(async()=>Response.json([road,building]))
  const result=await manual.run({...search,text:addressSearch.text})
  assert.ok('candidates' in result && !result.verified && result.candidates.length===2)
})

test('all parts of a house suffix are significant and the whole cluster must be small',async()=>{
  for (const suffix of ['a','/2','-2']) {
    const add=(row:typeof building)=>({...row,address:{...row.address,house_number:'81'+suffix}})
    const ref=harness(async()=>Response.json([add(building),add(shop)]))
    const result=await ref.run({...addressSearch,text:'Bulevar proleća 81'+suffix.toUpperCase()+', Novi Sad'})
    assert.ok('candidates' in result && result.verified && result.candidates.length===1)
    assert.equal(result.verified.privateLabel,'Bulevar proleća 81'+suffix)
  }
  const opposite={...shop,lat:'45.260028'}
  const ref=harness(async()=>Response.json([building,shop,opposite]))
  const result=await ref.run(addressSearch)
  assert.ok('candidates' in result && !result.verified && result.candidates.length===3)
  assert.equal(ref.calls.length,1)
})

test('when feature types are absent only an independently matching numbered address can break the tie',async()=>{
  const house={...building,class:undefined,type:undefined}
  const place={...shop,class:undefined,type:undefined,address:{...shop.address,shop:undefined}}
  for (const rows of [[house,place],[place,house],[place,{...house,lat:place.lat}]]) {
    const ref=harness(async()=>Response.json(rows))
    const result=await ref.run(addressSearch)
    assert.ok('candidates' in result && result.verified && result.candidates.length===1)
    assert.equal(result.verified.label,house.display_name)
    assert.equal(ref.requests.length,1)
  }
  for (const rows of [
    [place,{...house,display_name:'Drugi objekat, 81, Bulevar proleća, Novi Sad'}],
    [place,{...house,address:{...house.address,house_number:undefined}}],
    [house,{...place,addresstype:'house',type:'entrance'}],
    [house,{...place,class:'entrance'}],
    [shop,{...shop,lat:shop.lat,display_name:'Druga radnja, 81, Bulevar proleća, Novi Sad'}],
  ]) {
    const ref=harness(async()=>Response.json(rows))
    const result=await ref.run(addressSearch)
    assert.ok('candidates' in result && !result.verified)
    assert.deepEqual(ref.calls,[['BEGIN',{mode:'SEARCH'}]])
  }
})

test('a single result may not silently lose an entrance, a suffix or the supplied postcode', async()=>{
  for (const text of ['Bulevar proleća 81 ulaz B, Novi Sad','Bulevar proleća 81 A, Novi Sad',
    'Bulevar proleća 81, ulaz B, Novi Sad','Bulevar proleća 81, 11000 Novi Sad']) {
    const ref=harness(async()=>Response.json([{...building,address:{...building.address,postcode:'21000'}}]))
    const result=await ref.run({...addressSearch,text})
    assert.ok('candidates' in result && !result.verified)
    assert.deepEqual(ref.calls,[['BEGIN',{mode:'SEARCH'}]])
  }
})

test('never infer the requested number from a street, the display label, an entrance or another address',async()=>{
  for (const patch of [
    {house_number:undefined},{house_number:'82'},{house_number:'81a'},{house_number:'81/1'},
    {house_number:'81-1'},{entrance:'B'},{unit:'3'},{road:'Drugi bulevar'},{city:'Sombor'},
  ]){
    const different={...shop,address:{...shop.address,...patch}}
    for (const rows of [[different],[building,different],[building,{...different,lat:building.lat}]]){
      const ref=harness(async()=>Response.json(rows))
      const result=await ref.run(addressSearch)
      assert.ok('candidates' in result && !result.verified)
      assert.deepEqual(ref.calls,[['BEGIN',{mode:'SEARCH'}]])
    }
  }
  const otherShop={...shop,lat:building.lat,display_name:'Druga radnja, Bulevar proleća 81, Novi Sad'}
  for(const [text,rows] of [
    ['Bulevar proleća, Novi Sad',[building,shop]],
    ['Bulevar proleća 81',[building,shop]],
    ['Bulevar proleća 81, Sombor',[building,shop]],
    ['Bulevar proleća 81, Novi Sad, ulaz B',[building,shop]],
    [addressSearch.text,[building,{...shop,lat:'45.26035'}]],
    [addressSearch.text,[shop,otherShop]],
  ] as const) {
    const ref=harness(async()=>Response.json(rows))
    const result=await ref.run({...addressSearch,text})
    assert.ok('candidates' in result && !result.verified && result.candidates.length===2)
    assert.equal(ref.calls.length,1)
  }
})

test('reverse search saves the same registered settlement as the work profile when an extra hamlet is unknown', async () => {
  const address={country_code:'rs',city:'Grad Novi Sad',town:'Futog',hamlet:'Nezavedeni zaseok',road:'Primer ulica'}
  const ref=harness(async()=>Response.json({...hit,address}))
  const result=await ref.run(reverse)
  assert.equal(ref.requests.length,1)
  assert.equal(ref.calls.at(-1)?.[1].territoryId,'rs:n:802883')
  assert.equal(ref.calls.at(-1)?.[1].city,'Futog')
  assert.equal(ref.calls.at(-1)?.[1].placeId,null)
  assert.equal('city' in result && result.city,'Futog')
  assert.equal(JSON.stringify(ref.calls).includes(address.hamlet),false)
  assert.equal(JSON.stringify(ref.calls).includes(address.road),false)
})
