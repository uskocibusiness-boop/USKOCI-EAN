'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const {createHarness}=require('./ux-component-harness.cjs');
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const h=createHarness({'src/store/sesija.ts':{sesijaSada:()=>({user:null,accountRevision:1})},'src/data/supabaseClient.ts':{}});
const {decodeConversationInboxPage}=h.load('src/data/conversationInboxClientService.ts');
const page=kind=>({schema:'MY_CONVERSATIONS_PAGE_V1',accountId:id(1),authoritative:true,asOf:'2026-12-11T12:00:00Z',snapshotAt:'2026-12-11T12:00:00Z',nextCursor:null,
 items:[{kind:'GROUP',id:id(2),routeAgreementId:id(3),task:{id:id(4),title:'Zadatak'},counterpart:null,unreadMessageCount:1,
  lastMessage:{id:id(5),createdAt:'2026-12-11T11:59:59.999999Z',mine:false,kind,preview:kind==='TEXT'?'Potvrđena poruka':null}}]});
test('group inbox accepts authoritative TEXT, PHOTO and VOICE through the existing single page contract',()=>{
 for(const kind of ['TEXT','PHOTO','VOICE'])assert.deepEqual(decodeConversationInboxPage(page(kind),id(1)),page(kind));
});
test('group attachments do not loosen inbox ownership, cursor, media privacy or counterpart boundaries',()=>{
 const original=page('VOICE');assert.equal(decodeConversationInboxPage(original,id(99)),null);
 for(const mutate of [p=>p.items[0].lastMessage.path='private/path',p=>p.items[0].counterpart={profileId:id(7),displayName:'Foreign'},
  p=>p.items[0].lastMessage.kind='AUDIO',p=>p.items[0].lastMessage.preview='unverified voice text',p=>p.items[0].lastMessage.createdAt='2026-12-11T12:01:00Z']){
  const p=structuredClone(original);mutate(p);assert.equal(decodeConversationInboxPage(p,id(1)),null);
 }
});
