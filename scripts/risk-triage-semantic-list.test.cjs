'use strict';
// ROOT MASTER 09.12.2026, tačka 31: safety rules stay; the hardcoded "vague name" list is gone; catch-all stays refused.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const read=rel=>fs.readFileSync(path.join(__dirname,rel),'utf8');
const forward=read('sql/risk_triage_semantic_list_20261209.sql'),rollback=read('sql/rollback_risk_triage_semantic_list_20261209.sql');
const body=sql=>sql.slice(sql.indexOf('CREATE OR REPLACE FUNCTION'),sql.indexOf('$function$;')+11);
const fixture=[
 'create schema private;',
 "create function private.taxonomy_normalize_v1(t text) returns text language sql immutable as 'select lower(translate(btrim(t),''ŠĐČĆŽšđčćž'',''SDCCZsdccz''))';",
 'create table private.work_taxonomy_risk_rules(pattern text,decision text,enabled boolean);',
 "insert into private.work_taxonomy_risk_rules values('oruzj','BLOCKED',true),('lekov','REVIEW_REQUIRED',true);",
].join('\n');
async function db(sql){const d=new PGlite();await d.exec(fixture);await d.exec(body(sql));return d;}
const triage=async(d,l)=>(await d.query('select private.taxonomy_risk_triage_v1($1) v',[l])).rows[0].v;
test('new body: vague names reach Gemini, catch-all and invalid input still clarify, risk rules come first',async()=>{
 const d=await db(forward);
 try{
  for(const l of ['Digitalne usluge','Kućne usluge','Zanatske usluge','Fizički poslovi','Ručni rad','Klima','Nameštaj','Šišanje kose'])
   assert.equal(await triage(d,l),'LOW_RISK_CANDIDATE',l);
  for(const l of ['Ostalo','Razno','Bilo šta','Sve','ab','<x>'])assert.equal(await triage(d,l),'NEEDS_CLARIFICATION',l);
  assert.equal(await triage(d,'Prodaja oružja'),'BLOCKED');assert.equal(await triage(d,'Ostalo oružje'),'BLOCKED');
  assert.equal(await triage(d,'Dostava lekova'),'REVIEW_REQUIRED');
 }finally{await d.close();}
});
test('rollback body is the exact previous behaviour (negative control)',async()=>{
 const d=await db(rollback);
 try{for(const l of ['Klima','Nameštaj','Digitalne usluge'])assert.equal(await triage(d,l),'NEEDS_CLARIFICATION',l);}finally{await d.close();}
});
test('forward and rollback guard each other',()=>{
 const m=(s,t)=>/IS DISTINCT FROM '([0-9a-f]{32})'/.exec(s.slice(s.indexOf(`DO $${t}$`)))[1];
 assert.equal(m(forward,'post'),m(rollback,'pre'));assert.equal(m(rollback,'post'),m(forward,'pre'));
});
