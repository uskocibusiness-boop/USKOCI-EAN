import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import { cleanPhoto,photoLimit } from '../../supabase/functions/media/format.ts'
import { androidBaseImage } from '../../src/media/android-photo.ts'
import { prepareBatch } from '../../src/media/photo-batch.ts'
import * as session from '../../src/media/session.ts'
import * as upload from '../../src/media/upload.ts'

const id = '8a2ce4d3-00d4-43a5-b0c4-763759f27564'
function jpeg(width = 1) {
  const code = [1,...Array(16).fill(0)]
  const segment = (n: number, ...values: number[]) => [255,n,0,values.length + 2,...values]
  return new Uint8Array([
    255,216,...segment(219,0,...Array(64).fill(1)),...segment(192,8,0,1,width >> 8,width & 255,1,1,17,0),
    ...segment(196,0,...code),...segment(196,16,...code),...segment(218,1,1,0,0,63,0),63,255,217,
  ])
}


// Android 16 can preserve the auxiliary JPEG even when the intermediate
// encoding was PNG. Model the markers and the two images, not an Expo retry.
function ultra(base:Uint8Array, tag='urn:iso:std:iso:ts:21496:-1\0', extra=jpeg(3)) {
  const app=(n:number, s:string)=>[255,n,0,s.length+2,...Buffer.from(s,'binary')]
  return new Uint8Array([255,216,...app(225,'Exif\0\0\xff\xd9\xff\xd8'),
    ...app(tag.startsWith('http')?225:226,tag),...app(226,'MPF\0MM'),
    ...base.slice(2),...extra])
}

function signedIn(value:string, exp:number) {
  const body=Buffer.from(JSON.stringify({sub:'test',session_id:value,exp})).toString('base64url')
  return {user:{id:'test'},access_token:'test.'+body+'.test'}
}

test('a token rotation during the picker is distinct from a new sign-in or a change of user',()=>{
  const old=signedIn(id,10), next=signedIn(id,Math.ceil(Date.now()/1000)+3600)
  assert.equal(session.samePhotoSession(old,next),true)
  assert.equal(session.samePhotoSession(next,old),false)
  assert.equal(session.samePhotoSession(old,{...next,user:{id:'other'}}),false)
  assert.equal(session.samePhotoSession(old,signedIn('990b52fc-665c-4365-8351-914babb3bd99',1e10)),false)
  assert.equal(session.samePhotoSession({...old,access_token:'invalid'},next),false)
})

// Exercise the actual picker-to-upload client. Only native I/O, the bitmap
// codec and the server are simulated. The real JPEG checker runs on the input and final upload.
const compiled=ts.transpileModule(readFileSync(new URL('../../src/media/client.ts',import.meta.url),'utf8'),{
  compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022},
}).outputText

function phone(mode:'hdr'|'hdrTask'|'hdrOld'|'plain'|'broken'|'cancel'|'picker'|'decode'|'other'|'badSession'|'denied'|
  'dismiss'|'open'|'release'|'afterPick'|'duplicate',os='android',source='file:///cache/ImagePicker/test.jpg') {
  const cache={uri:'file:///cache/'}
  const saved=new Map<string,Uint8Array>([[source,jpeg()]])
  const formats:string[]=[], reserved:string[]=[], uploads:Uint8Array[]=[]
  const sourceAtPrepare:boolean[]=[]
  const counts={images:0,contexts:0}
  const controller=new AbortController()
  let auth=signedIn(id,1e10)
  class Failure extends Error { get code(){ return this.message } }
  class File {
    uri:string
    constructor(uri:string) { this.uri=uri }
    get exists(){return saved.has(this.uri)}
    get size(){return saved.get(this.uri)!.length}
    async bytes(){return saved.get(this.uri)!}
    delete(){assert.ok(saved.delete(this.uri))}
  }
  const native:Record<string,unknown>={
    'expo-image-picker':{launchImageLibraryAsync:async(options:{exif:boolean;base64:boolean})=>{
      assert.equal(options.exif,false)
      assert.equal(options.base64,false)
      if(mode==='picker') throw Error('private path')
      if(mode==='dismiss') return {canceled:true,assets:null}
      if(mode==='afterPick') controller.abort()
      if(mode==='badSession') auth=signedIn('990b52fc-665c-4365-8351-914babb3bd99',1e10)
      else auth=signedIn(id,1e10+1)
      const photo={uri:source,mimeType:source.endsWith('.heic')?'image/heic':'image/jpeg'}
      return {assets:mode==='duplicate'?[photo,photo]:[photo]}
    }},
    'expo-image-manipulator':{SaveFormat:{JPEG:'jpg',PNG:'png'},ImageManipulator:{
      manipulate(uri:string,opts:{maxWidth:number;maxHeight:number}){
        assert.equal(opts.maxWidth,opts.maxHeight)
        assert.ok([768,1920].includes(opts.maxWidth))
        assert.ok(saved.has(uri))
        if(mode==='open') throw Error('private path')
        counts.contexts++
        return {release(){counts.contexts--},async renderAsync(){
          if(mode==='decode') throw Error('unsupported source')
          counts.images++
          return {release(){counts.images--; if(mode==='release') throw Error('already closed')},async saveAsync({format}:{format:string}){
            formats.push(format)
            const file=cache.uri+'manipulator/'+formats.length+'.'+format
            const photo=jpeg()
            const bytes=new Uint8Array([255,216,255,225,0,8,69,120,105,102,0,0,...photo.slice(2)])
            const androidHdr=mode==='hdr' || mode==='hdrTask' || mode==='hdrOld'
            saved.set(file,androidHdr?ultra(bytes,mode==='hdrOld'
              ? 'http://ns.adobe.com/xap/1.0/\0xmlns:hdrgm="http://ns.adobe.com/hdr-gain-map/1.0/"'
              : undefined):mode==='broken'?new Uint8Array([...bytes,...photo]):bytes)
            if(mode==='cancel') controller.abort()
            return {uri:file}
          }}
        }}
      },
    }},
    'expo-file-system':{File,Paths:{cache}},
    'react-native':{Platform:{OS:os},AppState:{currentState:'active'}},
    'expo-crypto':{digest:async()=>new Uint8Array(32),CryptoDigestAlgorithm:{SHA256:'sha256'},randomUUID:()=>id},
    '@/data/client':{build:{url:'https://local.invalid'},backend:()=>({auth:{getSession:async()=>({data:{session:auth}})}})},
    '@/data/rpc':{Failure,commit:async(op:string)=>{
      if(op==='media.prepare'){sourceAtPrepare.push(saved.has(source));reserved.push(id);return {id}}
      assert.equal(op,'media.discard')
    }},
    'expo/fetch':{fetch:async(_:string,init:{body:Uint8Array})=>{
      uploads.push(init.body)
      return {status:mode==='denied'?403:200,ok:mode!=='denied',json:async()=>({id})}
    }},
    '../../supabase/functions/media/format':{cleanPhoto,photoLimit},
    './android-photo':{androidBaseImage},'./photo-batch':{prepareBatch},'./session':session,'./upload':upload,'./cache-name':{},
  }
  const client={} as typeof import('../../src/media/client.ts')
  new Function('exports','require',compiled)(client,(name:string)=>native[name])
  const check=(retained=false)=>{
    assert.deepEqual(counts,{images:0,contexts:0})
    if(mode!=='picker')assert.deepEqual([...saved.keys()],retained?[source]:[])
  }
  return {formats,reserved,uploads,check,sourceAtPrepare,run:(room=Infinity)=>client.pickPhotos(
    mode==='other'||mode==='hdrTask'||mode==='duplicate'?'TASK_PHOTO':'AVATAR',controller.signal,mode==='duplicate'?2:1,room)}
}

test('only a tagged Android gain map is removed before strict single-photo checking',()=>{
  const base=jpeg(768)
  const encoded=ultra(base)
  assert.throws(()=>cleanPhoto(encoded,true,true))
  assert.throws(()=>cleanPhoto(encoded,true))
  const primary=androidBaseImage(encoded)
  assert.deepEqual(cleanPhoto(primary,true),base)
  assert.deepEqual(cleanPhoto(cleanPhoto(primary,true),true,true),base)
  assert.throws(()=>cleanPhoto(androidBaseImage(ultra(jpeg(769))),true))
  const fake=ultra(base,'unrelated')
  const garbage=encoded.slice()
  garbage[garbage.length-jpeg(3).length]=1
  for (const wrong of [fake,garbage,encoded.slice(0,-1),new Uint8Array([...base,...jpeg()])]) {
    assert.equal(androidBaseImage(wrong),wrong)
    assert.throws(()=>cleanPhoto(wrong))
  }
  const invalid=encoded.slice()
  invalid[invalid.length-jpeg(3).length-3]=255
  assert.throws(()=>cleanPhoto(androidBaseImage(invalid)))
})

test('a camera gain map is flattened locally once, without changing the accepted JPEG format',async()=>{
  for(const kind of ['plain','hdr','hdrOld','other','hdrTask'] as const) {
    const p=phone(kind)
    const value=await p.run()
    assert.deepEqual(value.ids,[id])
    assert.deepEqual(p.formats,['jpg'])
    assert.equal(p.reserved.length,1)
    assert.equal(p.uploads.length,1)
    assert.deepEqual(cleanPhoto(p.uploads[0]!,true,true),jpeg())
    p.check()
  }
})

test('a bad image, interruption, new login or exhausted room never reserves a file',async()=>{
  for (const [kind,os,error] of [['picker','android','PHOTO_PICKER'],['hdr','ios','PHOTO_ENCODING'],
    ['broken','android','PHOTO_ENCODING'],['decode','android','PHOTO_ENCODING'],
    ['cancel','android','PHOTO_ENCODING'],['badSession','android','SESSION_EXPIRED'],
    ['plain','android','']] as const) {
    const p=phone(kind,os)
    await assert.rejects(p.run(kind==='plain'?1:Infinity),(cause:unknown)=>{
      assert.ok(cause instanceof Error)
      return error?cause.message===error:cause.constructor.name==='PhotoBytesExceeded'
    })
    assert.equal(p.reserved.length+p.uploads.length,0)
    assert.deepEqual(p.formats,['decode','picker'].includes(kind)?[]:['jpg'])
    p.check()
  }
})

test('a denied upload cannot trigger image conversion or another reservation',async()=>{
  const p=phone('denied')
  await assert.rejects(p.run(),/UNAVAILABLE/)
  assert.deepEqual(p.formats,['jpg'])
  assert.equal(p.reserved.length,1)
  assert.equal(p.uploads.length,1)
  p.check()
})

test('picker copies are gone before reservation, library originals and unrelated cache entries stay untouched',async()=>{
  for(const [os,uri,keep] of [
    ['ios','file:///cache/ImagePicker/photo.heic',false],
    ['android','file:///cache/ImagePicker/photo.jpeg',false],
    ['ios','ph://fixture',true],
    ['android','content://library/ImagePicker/original.jpg',true],
    ['android','file:///cache/another/ImagePicker/original.jpg',true],
  ] as const){
    const p=phone('plain',os,uri)
    assert.deepEqual((await p.run()).ids,[id])
    assert.deepEqual(p.sourceAtPrepare,[keep])
    assert.deepEqual(cleanPhoto(p.uploads[0]!,true,true),jpeg())
    p.check(keep)
  }
})

test('picker dismissal or cancellation before opening a bitmap never starts a transfer',async()=>{
  const dismissed=phone('dismiss')
  assert.deepEqual((await dismissed.run()).ids,[])
  dismissed.check(true)
  const canceled=phone('afterPick')
  await assert.rejects(canceled.run(),/UNAVAILABLE/)
  canceled.check()
  for(const p of [dismissed,canceled])assert.equal(p.reserved.length+p.uploads.length+p.formats.length,0)
})

test('opening errors are local, and an already released bitmap cannot strand its context',async()=>{
  const failed=phone('open')
  await assert.rejects(failed.run(),/PHOTO_ENCODING/)
  assert.equal(failed.reserved.length+failed.uploads.length,0)
  failed.check()
  const closed=phone('release')
  assert.deepEqual((await closed.run()).ids,[id])
  closed.check()
})

test('a repeated picker URI remains readable until its last use',async()=>{
  const p=phone('duplicate')
  assert.equal((await p.run()).ids.length,2)
  p.check()
})
