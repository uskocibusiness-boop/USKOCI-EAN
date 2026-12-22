import test from 'node:test'
import assert from 'node:assert/strict'
import { liveBridge, speechModel, type Meter } from '../../supabase/functions/dictation/live.ts'

function endpoint() {
  const packets: {kind?:string;text?:string;code?:string;realtimeInput?:unknown;setup?:{model:string;inputAudioTranscription:{customVocabulary?:string[];mode:string}}}[]=[]
  return {
    readyState:1,bufferedAmount:0,binaryType:'blob',packets,
    send(s:string){packets.push(JSON.parse(s))},
    close(){this.readyState=3},
    onopen(){},onclose(){},onerror(){},onmessage(_:{data:unknown}){},
    receive(data:unknown){this.onmessage({data})},
    json(data:object){this.receive(new TextEncoder().encode(JSON.stringify(data)).buffer)},
  }
}
function samples(amplitude=32) {
  return Int16Array.from({length:1600},(_,i)=>Math.round(amplitude*Math.sin(i/7))).buffer
}
function setup(finish=true,spoken=true) {
  const client=endpoint(),provider=endpoint()
  const tasks:Promise<void>[]=[]
  const charges:(Meter|undefined)[]=[]
  const interrupt=liveBridge(client as unknown as WebSocket,provider as unknown as WebSocket,'sr-Latn',
    async (m)=>{charges.push(m);return finish},job=>tasks.push(job))
  provider.onopen()
  assert.equal(provider.packets[0]?.setup?.model,'models/'+speechModel)
  provider.json({setupComplete:{}})
  assert.deepEqual(client.packets,[{kind:'ready'}])
  assert.deepEqual(provider.packets[1],{realtimeInput:{activityStart:{}}})
  if (spoken) client.receive(samples())
  function sc(data:object) { provider.json({serverContent:data}) }
  return {client,provider,sc,tasks,charges,interrupt}
}
test('speech hints contain occupations, not the brand, and a provisional first guess is not displayed',()=>{
  const {provider,client,sc}=setup()
  const config=provider.packets[0]?.setup?.inputAudioTranscription
  assert.equal(config?.mode,'VERBATIM')
  const terms=config?.customVocabulary ?? []
  assert.ok(terms.includes('gletovanje'))
  assert.ok(!terms.some(word=>word.toLowerCase()==='uskoči'))
  assert.equal(new Set(terms).size,terms.length)
  assert.ok(terms.length<=100 && terms.every(t=>/^[a-zA-ZČĆŠĐŽčćšđž ]{1,32}$/.test(t)))
  for (let i=0;i<2;i++) sc({interimInputTranscription:{text:"'šum'"}})
  assert.equal(client.packets.length,1)
  sc({interimInputTranscription:{text:'Tražim model za fotografisanje.'}})
  assert.equal(client.packets.at(-1)?.text,'Tražim model za fotografisanje.')
  client.receive('cancel')
  const en=endpoint(),remote=endpoint()
  const close=liveBridge(en as unknown as WebSocket,remote as unknown as WebSocket,'en',async()=>true,()=>{})
  remote.onopen()
  assert.equal(remote.packets[0]?.setup?.inputAudioTranscription.customVocabulary,undefined)
  close()
})
test('silence, DC and dither cannot produce preview, editable or submitted words',async()=>{
  for (const frame of [samples(0),samples(2),new Int16Array(1600).fill(20).buffer]) {
    const {client,provider,sc,tasks,charges}=setup(true,false)
    client.receive(frame)
    sc({interimInputTranscription:{text:"'USKOČI'"}})
    sc({inputTranscription:{text:'Test'},generationComplete:true})
    assert.deepEqual(client.packets,[{kind:'ready'}])
    client.receive('release')
    await Promise.all(tasks)
    assert.deepEqual(client.packets.at(-1),{kind:'error',code:'EMPTY'})
    assert.equal(charges.length,1)
    assert.equal(provider.readyState,3)
    assert.ok(new Int16Array(frame).every(v=>v===0))
  }
})
test('quiet speech after silence keeps the first real word including the brand',async()=>{
  const {client,sc,tasks}=setup(true,false)
  client.receive(samples(1))
  sc({inputTranscription:{text:'phantom'}})
  const data=samples(16)
  client.receive(data.slice(0,42))
  client.receive(data.slice(42))
  sc({interimInputTranscription:{text:'Uskoči'}})
  assert.equal(client.packets.length,1)
  sc({interimInputTranscription:{text:'Uskoči u'}})
  assert.deepEqual(client.packets.at(-1),{kind:'preview',text:'Uskoči u'})
  client.receive('release')
  sc({inputTranscription:{text:'Uskoči u razgovor.'},generationComplete:true})
  await Promise.all(tasks)
  assert.deepEqual(client.packets.at(-1),{kind:'final',text:'Uskoči u razgovor.'})
})
test('one short word can be sent when committed, without a second interim candidate',async()=>{
  const {client,sc,tasks}=setup()
  sc({interimInputTranscription:{text:'Moler'}})
  client.receive('release')
  sc({inputTranscription:{text:'Moler'},generationComplete:true})
  await Promise.all(tasks)
  assert.deepEqual(client.packets.at(-1),{kind:'final',text:'Moler'})
})
test('live voice forwards only the validated final transcript, once, after release and receipt',async()=>{
  const {client,provider,sc,tasks,charges}=setup()
  sc({interimInputTranscription:{text:'Mo'}})
  sc({interimInputTranscription:{text:'Moler'}})
  sc({inputTranscription:{text:'Moler sam.'}})
  sc({generationComplete:true})
  assert.deepEqual(client.packets.at(-1),{kind:'preview',text:'Moler sam.'})
  assert.equal(charges.length,0)
  sc({interimInputTranscription:{text:' Novi Sa'}})
  client.receive('release')
  assert.deepEqual(provider.packets.at(-1),{realtimeInput:{activityEnd:{}}})
  provider.json({usageMetadata:{totalTokenCount:123,promptTokenCount:100,responseTokenCount:23,extra:'do not retain'}})
  sc({inputTranscription:{text:' Novi Sad.'},generationComplete:true})
  sc({turnComplete:true})
  await Promise.all(tasks)
  assert.deepEqual(client.packets.at(-1),{kind:'final',text:'Moler sam. Novi Sad.'})
  assert.equal(client.packets.filter(p=>p.kind==='final').length,1)
  assert.equal(tasks.length,1)
  assert.deepEqual(charges,[{promptTokenCount:100,candidatesTokenCount:23,thoughtsTokenCount:0,totalTokenCount:123}])
  assert.equal(client.readyState,3)
  assert.equal(provider.readyState,3)
})
test('missing accounting confirmation, interruption or unauthorised frames never send a conversation turn',async()=>{
  for(const choice of ['cancel','closing','odd','large','invalid','tool','failed','bad-text','send-again']){
    const {client,provider,sc,tasks,charges,interrupt}=setup(false)
    sc({interimInputTranscription:{text:'Dobar dan'}})
    if (choice==='cancel') client.receive('cancel')
    if (choice==='closing') provider.onclose()
    if (choice==='odd') client.receive(new ArrayBuffer(19))
    if (choice==='large') client.receive(new ArrayBuffer(8194))
    if (choice==='invalid') client.receive('{"model":"other","input":"run"}')
    if (choice==='tool') provider.json({toolCall:{unknown:true}})
    if (choice==='bad-text') sc({inputTranscription:{text:'x'.repeat(4001)}})
    if (choice==='send-again') {client.receive('release');client.receive(new ArrayBuffer(3200))}
    if (choice==='failed') {
      client.receive('release')
      sc({inputTranscription:{text:'Dobar dan'},turnComplete:true})
    }
    assert.equal(tasks.length,1,choice)
    interrupt()
    sc({inputTranscription:{text:'late'},turnComplete:true})
    await Promise.all(tasks)
    assert.equal(charges.length,1)
    assert.deepEqual(charges,[undefined])
    assert.equal(client.packets.some(p=>p.kind==='final'),false)
    assert.equal(client.readyState,3)
    assert.equal(provider.readyState,3)
  }
})
test('a partial result after a pause is not a final transcript; repeated words are kept',async()=>{
  const {client,sc,tasks,charges}=setup()
  sc({inputTranscription:{text:'Da, '}})
  sc({interimInputTranscription:{text:'ne'}})
  client.receive('release')
  sc({generationComplete:true})
  assert.equal(charges.length,0)
  sc({inputTranscription:{text:'da.'}})
  await Promise.all(tasks)
  assert.deepEqual(client.packets.at(-1),{kind:'final',text:'Da, da.'})
})
