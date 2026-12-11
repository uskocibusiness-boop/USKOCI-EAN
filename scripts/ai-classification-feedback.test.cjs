'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const facts=[{key:'need.people_needed',value:2,evidence:'trebaju mi dvojica'}];
const turn=(assistantMessage,next='ACK')=>({assistantMessage,safety:'ALLOW',proposals:facts,
  dialogue:{next,questionKey:'NONE',taskRelation:'CONTINUE'}});
const resolved={clarifications:[],failures:[],unresolvedServices:[]};
const plan={proposals:[{service:'Lektura',action:'REUSE_EXISTING'}]};

test('catalog feedback keeps Gemini prose without word or punctuation classifiers',async()=>{
  const {withUnresolvedSinglePassReply:guard}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  for(const message of [
    'Profil nije sačuvan niti aktiviran. Objava zahteva Vašu potvrdu.',
    'Профил није сачуван. Да ли желите још неко објашњење?',
    'Pitali ste „da li je zadatak objavljen?“; objava zahteva Vašu potvrdu.',
    'Opis ostaje u nacrtu. Cena je 3.000 dinara za ceo posao.',
    'U redu, svi navedeni podaci ostaju isti.',
  ]) for(const built of [null,{failures:[{code:'CATALOG_UNAVAILABLE'}]},
    {unresolvedServices:['Lektura'],unconfirmedModeServices:['Lektura']}]) {
    const source=turn(message);
    assert.equal(guard(source,built,null),source);
  }
});

test('unresolved catalog demotes only REVIEW metadata and retains independent facts',async()=>{
  const {withUnresolvedSinglePassReply:guard}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const source=turn('Razumem uslugu i cenu. Pregled zahteva Vašu potvrdu.','REVIEW');
  for(const built of [null,{failures:['NO_MATCH']},{unresolvedServices:['Lektura']},
    {unconfirmedModeServices:['Lektura']}]) {
    const result=guard(source,built,built?plan:null);
    assert.equal(result.assistantMessage,source.assistantMessage);
    assert.equal(result.proposals,facts);assert.equal(result.safety,'ALLOW');
    assert.equal(result.dialogue.next,'ACK');assert.equal(result.dialogue.questionKey,'NONE');
  }
  assert.equal(guard(source,resolved,plan),source);
  assert.equal(guard(source,null,null,{classificationCurrent:true}),source);
});

test('an unconfirmed older service never invents or replaces the current business question',async()=>{
  const {withUnresolvedSinglePassReply:guard}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const built={unconfirmedModeServices:['Električarski radovi'],unresolvedServices:['Električarski radovi']};
  for(const message of ['Prevođenje radite onlajn. Koje jezike prevodite?','Cena ostaje ista.']) {
    const source={assistantMessage:message,safety:'ALLOW',patch:{skills:['Električarski radovi','Prevođenje']}};
    assert.equal(guard(source,built,null),source);
  }
});

test('a taxonomy clarification cannot replace Gemini’s complete reply or independent facts',async()=>{
  const {withUnresolvedSinglePassReply:guard}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const question='Nudite li samo nošenje stvari ili i prevoz svojim vozilom?';
  const source=turn(`Razumem da nosite stvari bez kombija. ${question}`,'REVIEW');
  const result=guard(source,{clarifications:[{ambiguityPrompt:question}]},null);
  assert.equal(result.assistantMessage,source.assistantMessage);
  assert.equal(result.dialogue.next,'ACK');
  assert.equal(result.proposals,facts);
  const worker={assistantMessage:source.assistantMessage,safety:'ALLOW',patch:{displayName:'Ana'},serviceChanges:[]};
  assert.equal(guard(worker,{clarifications:[{ambiguityPrompt:question}]},null),worker);
});

test('prior technical correction and safety holds retain existing behavior',async()=>{
  const {withUnresolvedSinglePassReply:guard}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const source=turn('Cena ostaje ista.');
  assert.equal(guard(source,null,null),source);
  const original=turn('Zadatak je objavljen.');
  const corrected={...original,assistantMessage:'Mesto nije promenjeno. Gde se prevoz završava?'};
  assert.equal(guard(corrected,null,null),corrected);
  for(const safety of ['REVIEW','BLOCK']) {
    const held={...original,safety};
    assert.equal(guard(held,null,null),held);
  }
});
