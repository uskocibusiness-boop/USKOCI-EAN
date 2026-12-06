'use strict';
// O-33 (owner, 06.12.2026): ratings in two tabs, "O meni" and "Koje sam dao/la", each review with the role it was given in.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {createHarness}=require('./ux-component-harness.cjs');
const read=f=>fs.readFileSync(path.join(__dirname,'..',f),'utf8');
const A='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',B='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const agreement=(myRole)=>({id:'cccccccc-cccc-4ccc-8ccc-cccccccccccc',stanje:'COMPLETED',naslov:'Krečenje sobe',ucesnici:[
 {id:A,profilId:null,ime:'Ja',inicijali:'J',uloga:myRole,viSte:true},
 {id:B,profilId:null,ime:'Druga strana',inicijali:'D',uloga:myRole==='uskocer'?'narucilac':'uskocer',viSte:false}]});
const context={targetAccountId:B,review:{rating:5,createdAt:'2026-12-01T10:00:00Z',comment:null}};

test('the tabs carry the owner\'s words',()=>{
 const s=read('src/ui/reviews/RatingsPresentation.tsx');
 assert.match(s,/\{ key: 'received', label: 'O meni' \}, \{ key: 'given', label: 'Koje sam dao\/la' \}/);
});

test('a given rating knows the role it was given in',()=>{
 const {givenRating}=createHarness({}).load('src/ui/reviews/givenRatings.ts');
 assert.equal(givenRating(agreement('uskocer'),context).givenAs,'WORKER');
 assert.equal(givenRating(agreement('narucilac'),context).givenAs,'REQUESTER');
 const unknown=agreement('narucilac');unknown.ucesnici[0].viSte=false;
 assert.equal(givenRating(unknown,context).givenAs,null);
 assert.equal(givenRating(agreement('uskocer'),context).person.name,'Druga strana');
});

test('received and given rows say the role in the same words',()=>{
 assert.match(read('src/ui/reviews/RatingsPresentation.tsx'),/row\.givenAs === 'WORKER' \? 'kad uskačete' : row\.givenAs === 'REQUESTER' \? 'kad tražite pomoć' : null/);
 assert.match(read('src/ui/reviews/ReceivedReviewsList.tsx'),/item\.receivedAs === 'WORKER' \? 'kad uskačete' : 'kad tražite pomoć'/);
});
