import test from 'node:test'
import assert from 'node:assert/strict'
import {liveDictation} from '../../src/dictation/live.ts'
import {liveEndpoint,liveEvent,openLiveSocket,type VoiceSocket} from '../../src/dictation/network.ts'
import {liveScript} from '../../src/dictation/script.ts'
import type {Frame} from '../../src/dictation/pcm.ts'

type Ports = Parameters<typeof liveDictation>[0]

function deferred<T>() {
  let resolve!:(v:T)=>void
  const promise=new Promise<T>(yes=>{resolve=yes})
  return {promise,resolve}
}
function socket(){
  const sent:(ArrayBuffer|string)[]=[], originals:ArrayBuffer[]=[]
  let closed=0
  const ws:VoiceSocket={
    readyState:1,onopen:null,onmessage:null,onclose:null,onerror:null,
    send(data){
      if (typeof data==='string') sent.push(data)
      else {sent.push(data.slice(0));originals.push(data)}
    },
    close(){closed++},
  }
  function event(kind:string,text?:string) { ws.onmessage?.({data:JSON.stringify({kind,text})}) }
  return {ws,sent,event,originals,closed:()=>closed}
}
function fixture(override:Partial<Ports>={}){
  const out=socket()
  const previews:string[]=[], results:[string|undefined,boolean|undefined][]=[]
  let buffer!:(frame:Frame)=>void, interrupted!:()=>void
  let start=0, stop=0, connects=0, permission=0, active=true
  const session=liveDictation({
    language:'sr-Latn',
    permission:async()=>{permission++;return true},foreground:async()=>true,active:()=>active,
    microphone:(chunk,lost)=>{
      buffer=chunk
      interrupted=lost
      return {start:async()=>{start++},stop:()=>{stop++}}
    },
    connect:async()=>{connects++;return out.ws},render:()=>{},
    close:(text,submit)=>results.push([text,submit]),preview:text=>previews.push(text),
    ...override,
  })
  const audio=(value=1,n=1600)=>buffer({channels:1,sampleRate:16000,data:new Int16Array(n).fill(value).buffer})
  return {...out,session,previews,results,counts:()=>({start,stop,connects,permission}),active:(v:boolean)=>{active=v},
    audio,buffer:(frame:Frame)=>buffer(frame),interrupt:()=>interrupted()}
}

test('only the configured hosted project can receive authenticated socket headers, never URL data',async()=>{
  const build={url:'https://project.supabase.co',publishableKey:'synthetic-public',target:'staging'}
  const auth={user:{id:'owner'},access_token:'synthetic-session'}
  const {signal}=new AbortController()
  const ws=socket().ws
  let opened=0
  const open=(url:string,headers:Record<string,string>)=>{
    opened++
    assert.equal(url,'wss://project.supabase.co/functions/v1/dictation')
    assert.deepEqual(headers,{Authorization:'Bearer synthetic-session',apikey:'synthetic-public',
      'x-dictation-request':'fixture-id','x-dictation-language':'sr-Cyrl'})
    return ws
  }
  for (const change of [{target:'local'},{target:'other'},{url:'http://project.supabase.co'},
    {url:'https://project.supabase.co/?id=1'},{url:'https://project.supabase.co.example.test'},
    {url:'https://user@project.supabase.co'},{publishableKey:''}]){
    assert.equal(liveEndpoint({...build,...change}),undefined)
    await assert.rejects(openLiveSocket({...build,...change},'owner','fixture-id','sr-Cyrl',signal,
      async()=>assert.fail('no session lookup'),open),/DICTATION_UNAVAILABLE/)
  }
  await assert.rejects(openLiveSocket(build,'other','fixture-id','sr-Cyrl',signal,async()=>auth,open),/SESSION_EXPIRED/)
  const cancelled=new AbortController()
  await assert.rejects(openLiveSocket(build,'owner','fixture-id','sr-Cyrl',cancelled.signal,
    async()=>{cancelled.abort();return auth},open),/SESSION_EXPIRED/)
  assert.equal(opened,0)
  assert.equal(await openLiveSocket(build,'owner','fixture-id','sr-Cyrl',signal,async()=>auth,open),ws)
  assert.equal(opened,1)
})

test('nothing before a deliberate start, microphone grant and foreground check',async()=>{
  for (const stage of ['denied','blur','cancel']){
    const permission=deferred<boolean>()
    const f=fixture({permission:()=>permission.promise,foreground:async()=>stage!=='blur'})
    assert.deepEqual(f.counts(),{start:0,stop:0,connects:0,permission:0})
    const work=f.session.begin()
    if (stage==='cancel') f.session.cancel()
    permission.resolve(stage!=='denied')
    await work
    if(stage==='denied') assert.equal(f.session.phase(),'denied')
    assert.deepEqual(f.counts(),{start:0,stop:0,connects:0,permission:0})
    assert.deepEqual(f.sent,[])
    f.session.cancel()
    assert.deepEqual(f.results,[[undefined,false]])
  }
})

test('buffer the first syllable until ready; replace previews, flush the tail and release exactly once',async()=>{
  for (const send of [true,false]){
    const f=fixture()
    await Promise.all([f.session.begin(),f.session.begin()])
    assert.equal(f.session.phase(),'capture')
    f.audio(31)
    assert.equal(f.sent.length,0)
    f.event('ready')
    assert.equal(new DataView(f.sent[0] as ArrayBuffer).getInt16(0,true),31)
    f.event('preview','Tre')
    f.event('preview','Treba mi')
    f.event('preview','Treba mi')
    assert.deepEqual(f.previews,['Tre','Treba mi'])
    f.audio(32,71)
    f.session.stop(send)
    f.session.stop(!send)
    assert.deepEqual(f.sent.map(e=>typeof e==='string'?e:e.byteLength),[3200,142,'release'])
    assert.ok(f.originals.every(b=>new Uint8Array(b).every(value=>value===0)))
    assert.deepEqual(f.results,[])
    const late=f.ws.onmessage!
    f.event('final',' Treba  mi stolar. ')
    late({data:'{"kind":"final","text":"second"}'})
    f.session.cancel()
    assert.deepEqual(f.results,[['Treba mi stolar.',send]])
    assert.deepEqual(f.counts(),{start:1,stop:1,connects:1,permission:1})
    assert.equal(f.closed(),1)
  }
})

test('release while connecting defers only the transfer, never the microphone stop',async()=>{
  const link=deferred<VoiceSocket>()
  const started=deferred<void>()
  const f=fixture({connect:async()=>{started.resolve();return link.promise}})
  const pending=f.session.begin()
  await started.promise
  f.audio(53)
  f.session.stop(true)
  assert.equal(f.counts().stop,1)
  assert.equal(f.session.phase(),'waiting')
  link.resolve(f.ws)
  await pending
  assert.equal(f.sent.length,0)
  f.event('ready')
  assert.deepEqual(f.sent.map(e=>typeof e==='string'?e:e.byteLength),[3200,'release'])
  f.event('final','Tekst')
  assert.deepEqual(f.results,[['Tekst',true]])
})

test('a swipe or session change before ready clears pending audio and never reactivates a late connection',async()=>{
  for(const action of ['cancel','interrupt'] as const){
    const link=deferred<VoiceSocket>(),started=deferred<void>()
    const f=fixture({connect:async()=>{started.resolve();return link.promise}})
    const pending=f.session.begin()
    await started.promise
    f.audio()
    if(action==='cancel') f.session.cancel()
    else f.session.interrupt!()
    link.resolve(f.ws)
    await pending
    f.event('ready')
    f.event('final','Late')
    assert.deepEqual(f.sent,['cancel'])
    assert.equal(f.closed(),1)
    assert.equal(f.counts().stop,1)
    assert.deepEqual(f.results,[[undefined,false]])
  }
})

test('cancelling during a delayed microphone acquisition never opens the speech socket',async()=>{
  const starting=deferred<void>(),acquired=deferred<void>()
  let stopped=0
  const f=fixture({microphone:()=>({start:async()=>{starting.resolve();await acquired.promise},stop:()=>stopped++})})
  const task=f.session.begin()
  await starting.promise
  f.session.cancel()
  acquired.resolve()
  await task
  assert.equal(stopped,1)
  assert.equal(f.counts().connects,0)
  assert.deepEqual(f.results,[[undefined,false]])
})

test('sign out after release discards late previews and finals without sending a second control frame',async()=>{
  const f=fixture()
  await f.session.begin()
  f.event('ready')
  f.audio()
  f.event('preview','Ovo je privatno')
  const late=f.ws.onmessage!
  f.session.stop(true)
  f.session.cancel()
  late({data:'{"kind":"final","text":"Late"}'})
  assert.deepEqual(f.results,[[undefined,false]])
  assert.deepEqual(f.sent.filter(x=>typeof x==='string'),['release'])
  assert.equal(f.closed(),1)
})

test('interruption, premature final and disconnection preserve only a manually editable preview',async()=>{
  for(const loss of ['blur','drop','native','premature','error','invalid','empty','silentEnd','missedFocus']){
    const f=fixture()
    await f.session.begin()
    f.event('ready')
    f.audio()
    f.event('preview','Sačuvani deo')
    if(loss==='blur') f.session.interrupt!()
    if(loss==='native') f.interrupt()
    if(loss==='drop') f.ws.onclose!()
    if(loss==='premature') f.event('final','Neželjeno')
    if(loss==='error') f.ws.onmessage!({data:'{"kind":"error","code":"LIMIT"}'})
    if(loss==='invalid') f.event('preview','\u0000')
    if(loss==='empty'){f.session.stop(true);f.event('final','   ')}
    if(loss==='silentEnd'){f.session.stop(true);f.ws.onmessage!({data:'{"kind":"error","code":"EMPTY"}'})}
    if(loss==='missedFocus'){f.session.stop(true);f.active(false);f.event('final','Neželjeno');f.active(true)}
    assert.equal(f.session.phase(),'partial',loss)
    assert.deepEqual(f.results,[])
    f.session.stop(true)
    assert.deepEqual(f.results,[['Sačuvani deo',false]])
    assert.equal(f.counts().stop,1)
  }
})

test('a failed transfer of the last short frame cannot leave a waiting panel or send a partial result',async()=>{
  const f=fixture()
  await f.session.begin()
  f.event('ready')
  f.audio()
  f.event('preview','Nedovršeno')
  f.audio(32,71)
  f.ws.send=()=>{throw Error('disconnected')}
  f.session.stop(true)
  assert.equal(f.session.phase(),'partial')
  assert.deepEqual(f.results,[])
  f.session.stop(false)
  assert.deepEqual(f.results,[['Nedovršeno',false]])
})

test('ready and final deadlines stop resources and never authorize a delayed response',async t=>{
  t.mock.timers.enable({apis:['setTimeout','setInterval']})
  for (const stage of ['connecting','finishing']){
    const f=fixture()
    await f.session.begin()
    if(stage==='finishing') f.event('ready')
    f.audio()
    if(stage==='finishing')f.event('preview','Deo')
    f.session.stop(true)
    t.mock.timers.tick(14_999)
    assert.equal(f.session.phase(),'waiting')
    t.mock.timers.tick(1)
    assert.equal(f.session.phase(),stage==='connecting'?'connection':'partial')
    assert.equal(f.closed(),1)
    f.event('final','Late')
    assert.deepEqual(f.results,[])
    f.session.cancel()
  }
})

test('120 seconds ends capture but even a late finger release can only produce an editable transcript',async t=>{
  t.mock.timers.enable({apis:['setTimeout','setInterval']})
  const f=fixture()
  await f.session.begin()
  f.event('ready')
  f.audio()
  t.mock.timers.tick(119_999)
  assert.equal(f.session.phase(),'capture')
  t.mock.timers.tick(1)
  assert.equal(f.session.phase(),'waiting')
  f.session.stop(true)
  f.event('final','Sačuvani tekst')
  assert.deepEqual(f.results,[['Sačuvani tekst',false]])
  assert.equal(f.counts().stop,1)
})

test('an unresponsive microphone and a late final already waiting in the event queue cannot send',async t=>{
  t.mock.timers.enable({apis:['setTimeout','setInterval']})
  let now=1
  t.mock.method(performance,'now',()=>now)
  const mic=fixture()
  await mic.session.begin()
  mic.event('ready')
  mic.audio()
  now+=3_000
  t.mock.timers.tick(3_000)
  assert.equal(mic.session.phase(),'incomplete')
  assert.equal(mic.counts().stop,1)
  assert.deepEqual(mic.results,[])
  const late=fixture()
  await late.session.begin()
  late.event('ready')
  late.audio()
  late.event('preview','Deo')
  late.session.stop(true)
  now+=15_001
  late.event('final','Zakasneli odgovor')
  assert.equal(late.session.phase(),'partial')
  assert.deepEqual(late.results,[])
  late.session.stop(false)
  assert.deepEqual(late.results,[['Deo',false]])
})

test('a long handshake drains in order with opportunities to cancel and no duplicated release',async t=>{
  t.mock.timers.enable({apis:['setTimeout','setInterval']})
  for(const cancel of [true,false]){
    const f=fixture()
    await f.session.begin()
    for(let i=1;i<=26;i++)f.audio(i)
    f.session.stop(true)
    f.event('ready')
    assert.equal(f.sent.length,8)
    if(cancel)f.session.cancel()
    for(let i=0;i<5;i++) t.mock.timers.tick(12)
    const expected=Array.from({length:cancel?8:26},(_,i)=>i+1)
    assert.deepEqual(f.sent.map(x=>typeof x==='string'?x:new DataView(x).getInt16(0,true)),
      [...expected,cancel?'cancel':'release'])
    f.session.cancel()
  }
})

test('silence on the device or a confirmed empty release closes once, with no text to send',async()=>{
  for(const kind of ['noData','silent','tooShort','remote']){
    const closed:unknown[]=[]
    const f=fixture({close:(...args)=>closed.push(args)})
    await f.session.begin()
    const late=f.ws.onmessage!
    if(kind==='silent')f.audio(0)
    if(kind==='tooShort')f.audio(3,150)
    if(kind==='remote'){f.event('ready');f.audio()}
    f.session.stop(true)
    if(kind==='remote'){
      assert.deepEqual(closed,[])
      late({data:'{"kind":"error","code":"EMPTY"}'})
    }
    late({data:'{"kind":"final","text":"Late"}'})
    f.session.cancel()
    assert.deepEqual(closed,[[undefined,false,'empty']])
    assert.equal(f.counts().stop,1)
    assert.equal(f.closed(),1)
    assert.deepEqual(f.sent.filter(v=>typeof v==='string'),[kind==='remote'?'release':'cancel'])
  }
})

test('unconfirmed silence, transport failures and timeouts never become a silence notice',async()=>{
  for(const kind of ['premature','dropped','timeout','unexpected']){
    const f=fixture()
    await f.session.begin()
    f.event('ready')
    f.audio()
    if(kind!=='premature')f.session.stop(true)
    if(kind==='dropped')f.ws.onclose!()
    if(kind==='premature')f.ws.onmessage!({data:'{"kind":"error","code":"EMPTY"}'})
    if(kind==='timeout')f.ws.onmessage!({data:'{"kind":"error","code":"TIMEOUT"}'})
    if(kind==='unexpected')f.ws.onmessage!({data:'{"kind":"error","code":"EMPTY","extra":true}'})
    assert.deepEqual(f.results,[])
    assert.equal(f.closed(),1)
    assert.ok(['connection','incomplete'].includes(f.session.phase()))
    f.session.cancel()
  }
})

test('invalid frames and oversized startup queues cannot release a transcript',async()=>{
  for(const problem of ['rate','format','cap']){
    const f=fixture()
    await f.session.begin()
    if(problem==='rate'){f.audio();f.buffer({channels:1,sampleRate:44100,data:new ArrayBuffer(16)})}
    if(problem==='format')f.buffer({channels:1,sampleRate:16000,data:new ArrayBuffer(13)})
    if(problem==='cap')for(let i=0;i<151;i++)f.audio()
    f.session.stop(true)
    assert.equal(f.session.phase(),'incomplete')
    assert.deepEqual(f.sent,['cancel'])
    assert.deepEqual(f.results,[])
    f.session.cancel()
  }
})

test('one complete preview replaces the previous one, allows 4,000 characters and rejects provider payloads',()=>{
  const full='Ж'.repeat(4000)
  assert.deepEqual(liveEvent(JSON.stringify({kind:'final',text:full})),{kind:'final',text:full})
  for(const raw of [false,undefined,{},null,[],{kind:'ready',extra:'other'},{kind:'preview',text:'a\u202eb'},
    {kind:'final',text:full+'x'},{kind:'final',text:'a\u0000b'}, {kind:'preview',text:'x',meta:'hidden'}])
    assert.equal(liveEvent(JSON.stringify(raw)),undefined)
})

test('only Serbian Latin dictation transliterates plain Cyrillic words with Serbian case and digraphs',()=>{
  const alphabet='абвгдђежзијклљмнњопрстћуфхцчџш'
  assert.equal(liveScript(alphabet,'sr-Latn'),'abvgdđežzijklljmnnjoprstćufhcčdžš')
  assert.equal(liveScript('„Љиљана“, Његош, Џем и Ђорђе. ЉУДИ ЊИВА ЏАК!','sr-Latn'),
    '„Ljiljana“, Njegoš, Džem i Đorđe. LJUDI NJIVA DŽAK!')
  const protectedText='Google Gemini iPhone USKOČI еУправа АбЦ М2 @име #пут име@пример.срб https://пример.срб/Његош сајт.срб АБ-12 Київ'
  assert.equal(liveScript('Погледај '+protectedText,'sr-Latn'),'Pogledaj '+protectedText)
  for (const language of ['sr-Cyrl','bs','hr','mk','sl','sq','en'] as const)
    assert.equal(liveScript('Речи и Google Gemini na latinici.',language),'Речи и Google Gemini na latinici.')
  assert.equal(liveScript('љ'.repeat(4000),'sr-Latn'),'љ'.repeat(4000))
})

test('dictated Serbian house suffixes follow the selected script without rewriting IDs or links',()=>{
  const spoken='На Булевару 28а. Улица Липе број 3Б, улаз 8.'
  assert.equal(liveScript(spoken,'sr-Latn'),'Na Bulevaru 28a. Ulica Lipe broj 3B, ulaz 8.')
  assert.equal(liveScript(spoken,'sr-Cyrl'),spoken)
  const tokens='АБ-12 28а/1 28-а, 28а@example.invalid 28а.рс 123456а Ђ3 28аБ'
  assert.equal(liveScript('Проба '+tokens,'sr-Latn'),'Proba '+tokens)
  assert.equal(liveScript('Ознака 28 а','sr-Latn'),'Oznaka 28 a')
})

test('the final provider revision is transcribed independently even when it switches script',async()=>{
  const f=fixture()
  await f.session.begin()
  f.event('ready')
  f.audio()
  f.event('preview','Треба ми')
  f.event('preview','Treba mi')
  f.event('preview','Treba mi moler')
  f.session.stop(true)
  f.event('final','Треба ми столар у Ћуприји.')
  assert.deepEqual(f.previews,['Treba mi','Treba mi moler'])
  assert.deepEqual(f.results,[['Treba mi stolar u Ćupriji.',true]])
  const localScript=fixture({language:'sr-Cyrl'})
  await localScript.session.begin()
  localScript.event('ready')
  localScript.audio()
  localScript.event('preview','Љубљана')
  localScript.session.stop(false)
  localScript.event('final','Љубљана, Google')
  assert.deepEqual(localScript.previews,['Љубљана'])
  assert.deepEqual(localScript.results,[['Љубљана, Google',false]])
})

test('a late Android open after an ignored native close receives cancel and never the start buffer',async()=>{
  let state=0, closes=0
  const messages:(string|ArrayBuffer)[]=[]
  const opening:VoiceSocket={get readyState(){return state},onmessage:null,onopen:null,onerror:null,onclose:null,
    send:value=>messages.push(value),close(){closes++;if(state===1)state=3}}
  const f=fixture({connect:async()=>opening})
  await f.session.begin()
  for(let i=0;i<60;i++)f.audio()
  f.session.cancel()
  assert.equal(closes,1)
  assert.equal(opening.onmessage,null)
  state=1
  opening.onopen!()
  assert.equal(opening.onopen,null)
  assert.equal(closes,2)
  assert.deepEqual(messages,['cancel'])
  assert.deepEqual(f.results,[[undefined,false]])
})

test('a server session rejection discards the preview even after release',async()=>{
  const f=fixture()
  await f.session.begin()
  f.event('ready')
  f.audio()
  f.event('preview','Privremeno')
  f.session.stop(true)
  f.ws.onmessage!({data:'{"kind":"error","code":"SESSION"}'})
  f.session.stop(false)
  assert.deepEqual(f.results,[[undefined,false]])
})

test('the wire minimum is exactly 100 ms, including buffered audio before ready',async()=>{
  for (const readyFirst of [true,false]) for(const samples of [1599,1600]){
    const f=fixture()
    await f.session.begin()
    if(readyFirst)f.event('ready')
    f.audio(1,samples)
    f.session.stop(true)
    if(!readyFirst)f.event('ready')
    assert.deepEqual(f.sent.map(item=>typeof item==='string'?item:item.byteLength),
      samples<1600?['cancel']:[3200,'release'])
    f.session.cancel()
  }
})

test('a held release after an unreported native interruption never confirms a partial recording',async t=>{
  let now=1
  t.mock.method(performance,'now',()=>now)
  const f=fixture()
  await f.session.begin()
  f.event('ready')
  f.audio()
  f.event('preview','Хитан')
  now+=2600
  f.session.stop(true)
  assert.equal(f.session.phase(),'partial')
  assert.equal(f.sent.at(-1),'cancel')
  assert.deepEqual(f.results,[])
  f.session.stop(false)
  assert.deepEqual(f.results,[['Hitan',false]])
})

test('a queued native frame or late ready cannot hide the interruption before the watchdog runs',async t=>{
  let now=1
  t.mock.method(performance,'now',()=>now)
  for (const late of ['audio','ready']) {
    const f=fixture()
    await f.session.begin()
    f.audio()
    if (late==='audio') {f.event('ready');f.event('preview','Измена')}
    now+=2600
    if (late==='audio') f.audio()
    else f.event('ready')
    assert.equal(f.session.phase(),late==='audio'?'partial':'incomplete')
    assert.equal(f.sent.at(-1),'cancel')
    assert.equal(f.sent.length,late==='audio'?2:1)
    assert.deepEqual(f.results,[])
    f.session.cancel()
  }
})

test('full startup buffer and 120 seconds of PCM arrive once in order and timeout allows edits only',async t=>{
  t.mock.timers.enable({apis:['setTimeout','setInterval']})
  const f=fixture()
  await f.session.begin()
  for(let i=1;i<=150;i++) f.audio(i)
  assert.equal(f.sent.length,0)
  f.event('ready')
  for(let i=0;i<20;i++) t.mock.timers.tick(12)
  for(let i=151;i<=1200;i++) f.audio(i)
  assert.equal(f.session.phase(),'waiting')
  f.session.stop(true)
  f.session.stop(true)
  assert.equal(f.sent.length,1201)
  assert.ok(f.sent.slice(0,-1).every((x,i)=>typeof x!=='string' && x.byteLength===3200 && new DataView(x).getInt16(0,true)===i+1))
  assert.ok(f.originals.every(bytes=>new Uint8Array(bytes).every(v=>v===0)))
  assert.equal(f.sent.at(-1),'release')
  f.event('final','Измена')
  assert.deepEqual(f.results,[['Izmena',false]])
  assert.deepEqual(f.counts(),{start:1,stop:1,connects:1,permission:1})
})

test('a new microphone grant alone never opens the hosted stream',async()=>{
  let opened=0
  const {session,results}=fixture({permission:async()=> 'prompted',
    microphone:()=>{opened++;throw Error('unexpected start')},
    connect:async()=>{opened++;throw Error('unexpected connection')}})
  await session.begin()
  assert.equal(opened,0)
  assert.deepEqual(results,[[undefined,false]])
})
