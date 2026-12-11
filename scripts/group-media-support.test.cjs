'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const {createHarness}=require('./ux-component-harness.cjs');
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const h=createHarness({'src/store/sesija.ts':{sesijaSada:()=>({user:null,accountRevision:1})},'src/data/supabaseClient.ts':{}});
const {decodeSupportSnapshot}=h.load('src/data/supportCaseReadDecoders.ts');
const selected=media=>({kind:'GROUP_MESSAGE',id:id(1),revision:null,content:{groupId:id(2),sequence:'31',body:'',mine:true,createdAt:'2026-12-11T12:00:00Z',...(media?{media:[media]}:{})}});
const photo={assetId:id(3),kind:'PHOTO',byteSize:12345,contentType:'image/jpeg',width:1200,height:800,sha256:'a'.repeat(64)};
const voice={assetId:id(4),kind:'VOICE',byteSize:12345,contentType:'audio/mp4',durationMs:4200,sha256:'b'.repeat(64)};
test('selected group PHOTO and VOICE evidence retains exact bounded metadata alongside existing text snapshot',()=>{
 for(const item of [undefined,photo,voice]){const snapshot=selected(item);assert.deepEqual(decodeSupportSnapshot(snapshot),snapshot);}
});
test('selected group evidence rejects storage URLs, cross-kind shape, duplicate or over-limit media',()=>{
 const invalid=[{...photo,path:'private/path'},{...voice,url:'https://invalid.test/object'},{...voice,durationMs:300001},{...photo,width:1601},
  {...voice,byteSize:4194305},{...photo,byteSize:5242881},{...voice,contentType:'audio/ogg'},{...photo,kind:'VOICE'},
  {...photo,sha256:'not-a-hash'},{...voice,assetId:'foreign-path'}];
 for(const media of invalid)assert.equal(decodeSupportSnapshot(selected(media)),null,JSON.stringify(media));
 for(const media of [[],[photo,voice]])assert.equal(decodeSupportSnapshot({...selected(),content:{...selected().content,media}}),null);
 assert.equal(decodeSupportSnapshot({...selected(photo),content:{...selected(photo).content,participants:[id(9)]}}),null);
});
