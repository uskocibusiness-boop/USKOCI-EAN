import assert from 'node:assert/strict'
import test from 'node:test'
import {livePCM,liveRate,liveSeconds} from '../../src/dictation/pcm.ts'

function encoded(rate:number,tone:number,channels=1,pieces=997) {
  const blocks:ArrayBuffer[]=[]
  const pcm=livePCM(bytes=>blocks.push(bytes))
  const count=rate + Math.floor(rate * .037)
  for (let i=0; i<count; i+=pieces) {
    const size=Math.min(pieces,count-i)
    const data=new DataView(new ArrayBuffer(size*channels*2))
    for (let k=0; k<size; k++) {
      const sample=Math.round(12000*Math.sin(2*Math.PI*tone*(i+k)/rate))
      data.setInt16(k*channels*2,sample,true)
      if (channels===2) data.setInt16(k*4+2,sample,true)
    }
    pcm.push({channels,sampleRate:rate,data:data.buffer})
  }
  assert.ok(pcm.finish())
  assert.ok(blocks.slice(0,-1).every(bytes=>bytes.byteLength===3200))
  assert.ok(blocks.every(bytes=>bytes.byteLength<=3200 && bytes.byteLength%2===0))
  const data=Buffer.concat(blocks.map(bytes=>Buffer.from(bytes)))
  assert.equal(data.byteLength,Math.ceil(count*liveRate/rate)*2)
  return data
}

test('PCM16 keeps duration, level, frequency and order across fragmented hardware frames',()=>{
  for(const rate of [8000,16000,22050,24000,32000,44100,48000,96000]){
    const fragmented=encoded(rate,800)
    const whole=encoded(rate,800,2,rate*2)
    assert.ok(fragmented.equals(whole),String(rate))
    let worst=0
    for(let i=40; i<fragmented.byteLength/2-40; i++){
      const reference=12000*Math.sin(2*Math.PI*800*i/liveRate)
      worst=Math.max(worst,Math.abs(reference-fragmented.readInt16LE(i*2)))
    }
    assert.ok(worst<130,rate+' Hz, peak error '+worst)
  }
})

test('downsampling attenuates a 12 kHz input that would alias into speech',()=>{
  for(const rate of [44100,48000]){
    const samples=encoded(rate,12000)
    let peak=0
    for(let i=40;i<samples.byteLength/2-40;i++) peak=Math.max(peak,Math.abs(samples.readInt16LE(i*2)))
    assert.ok(peak<100,rate+' Hz, peak alias '+peak)
  }
})

test('little-endian stereo downmix, a short final frame and exactly one flush',()=>{
  const blocks:ArrayBuffer[]=[]
  const pcm=livePCM(bytes=>blocks.push(bytes))
  const data=new DataView(new ArrayBuffer(8))
  data.setInt16(0,-3000,true);data.setInt16(2,5000,true)
  data.setInt16(4,-32768,true);data.setInt16(6,-32768,true)
  pcm.push({sampleRate:16000,channels:2,data:data.buffer})
  assert.equal(blocks.length,0)
  assert.equal(pcm.finish(),true)
  assert.equal(pcm.finish(),false)
  assert.equal(blocks.length,1)
  assert.deepEqual([...new Uint8Array(blocks[0]!)],[232,3,0,128])
})

test('invalid and mid-stream format changes cannot produce further packets after cleanup',()=>{
  for(const [count,rate,length] of [[1,0,2],[1,44100.5,4],[3,16000,6],[1,16000,3],[1,48000,2],[2,16000,4]]){
    const pcm=livePCM(()=>assert.fail('cancelled transfer'))
    pcm.push({sampleRate:16000,channels:1,data:new Int16Array([1,2]).buffer})
    assert.throws(()=>pcm.push({sampleRate:rate!,channels:count!,data:new ArrayBuffer(length!)}),/AUDIO_FORMAT/)
    pcm.clear()
    assert.equal(pcm.finish(),false)
  }
})

test('a 120 second input cut never leaks extra samples despite a late oversized final frame',()=>{
  let bytes=0
  const pcm=livePCM(packet=>{ bytes+=packet.byteLength })
  const data=new ArrayBuffer((liveSeconds+1)*liveRate*2)
  new Int16Array(data)[0]=1
  assert.equal(pcm.push({sampleRate:16000,channels:1,data}),true)
  assert.ok(pcm.finish())
  assert.equal(bytes,3_840_000)
})
