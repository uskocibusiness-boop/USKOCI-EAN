'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const taxonomy=import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
const facts=[{key:'need.people_needed',value:2,evidence:'trebaju mi dvojica'}];
const turn=assistantMessage=>({assistantMessage,safety:'ALLOW',facts,
  dialogue:{taskRelation:'CONTINUE',priceUnit:'UNSPECIFIED',schedulePattern:'UNSPECIFIED',scheduleLimits:'KEEP'}});
const question='Nudite li samo nošenje stvari ili i prevoz svojim vozilom?';
const ambiguity={service:'Selidbe',mode:'ON_SITE',action:'NEEDS_CLARIFICATION',
  categoryId:'',parentId:'',path:[],ambiguityPrompt:question};

// D3 separates catalog decisions from conversational content before the
// authoritative review is built. A model no longer produces a REVIEW token.
test('catalog extraction preserves Gemini prose independently of malformed or absent decisions',async()=>{
  const {takeSinglePassTaxonomyV2:take}=await taxonomy;
  for(const message of [
    'Profil nije sačuvan niti aktiviran. Objava zahteva Vašu potvrdu.',
    'Профил није сачуван. Да ли желите још неко објашњење?',
    'Pitali ste „da li je zadatak objavljen?“; objava zahteva Vašu potvrdu.',
    'Opis ostaje u nacrtu. Cena je 3.000 dinara za ceo posao.',
    'U redu, svi navedeni podaci ostaju isti.',
  ]) for(const taxonomyDecisions of [undefined,[],[{invented:true}],[ambiguity]]) {
    const source=turn(message), result=take({...source,taxonomyDecisions});
    assert.deepEqual(result.output,source);
    assert.equal(result.output.facts,facts);
    assert.equal(result.valid,Array.isArray(taxonomyDecisions)&&!taxonomyDecisions[0]?.invented);
    assert.deepEqual(result.decisions,result.valid?taxonomyDecisions:[]);
  }
});

test('V2 ambiguity retains the complete reply and typed changes without creating a capture plan',async()=>{
  const {takeSinglePassTaxonomyV2:take,singlePassCapturePlanV2:plan}=await taxonomy;
  const assistantMessage='Razumem da nosite stvari bez kombija. '+question;
  const envelope={schema:'CATALOG_TREE_V2',catalogFingerprint:'a'.repeat(64),snapshot:{
    version:1,rootId:'00000000-0000-4000-8000-000000000001',nodes:[
      {id:'00000000-0000-4000-8000-000000000001',parentId:null,kind:'ROOT',label:'USKOČI',modes:[]},
      {id:'00000000-0000-4000-8000-000000000002',parentId:'00000000-0000-4000-8000-000000000001',
        kind:'SERVICE',label:'Selidbe',modes:['ON_SITE']},
    ]}};
  for(const [purpose,source] of [['NEED_SERVICE',turn(assistantMessage)],['WORKER_CAPABILITY',
    {assistantMessage,safety:'ALLOW',patch:{displayName:'Ana'},serviceChanges:[{action:'ADD',service:'Selidbe'}]}]]) {
    const result=take({...source,taxonomyDecisions:[ambiguity]});
    assert.equal(result.valid,true);
    assert.deepEqual(result.output,source);
    const args={purpose,envelope,expectedItems:[{service:'Selidbe',mode:'ON_SITE'}]};
    assert.equal(plan({...args,decisions:result.decisions}),null);
    const reuse={...ambiguity,action:'REUSE_EXISTING',categoryId:envelope.snapshot.nodes[1].id,ambiguityPrompt:''};
    assert.equal(plan({...args,decisions:[reuse]}).proposals[0].categoryId,reuse.categoryId);
  }
});

test('catalog extraction cannot change a technical correction or release a safety hold',async()=>{
  const {takeSinglePassTaxonomyV2:take}=await taxonomy;
  for(const safety of ['CLARIFY','REVIEW','BLOCK']) {
    const source={...turn('Mesto nije promenjeno. Gde se prevoz završava?'),safety,facts:[]};
    assert.deepEqual(take({...source,taxonomyDecisions:[ambiguity]}).output,source);
  }
});
