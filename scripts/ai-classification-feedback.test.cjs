'use strict';
const test=require('node:test'),assert=require('node:assert/strict');

test('unconfirmed taxonomy never announces review or a successful category write',async t=>{
  const {withUnresolvedSinglePassReply:guard}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const facts=[{key:'need.people_needed',value:2,evidence:'trebaju mi dvojica'}];
  const need=(next='REVIEW',message='Sve je spremno. Želite li da objavite zadatak?')=>({
    assistantMessage:message,safety:'ALLOW',proposals:facts,
    dialogue:{next,questionKey:'NONE',taskRelation:'CONTINUE'},
  });
  await t.test('REVIEW question cannot bypass a missing plan',()=>{
    const result=guard(need(),null,null);
    assert.equal(result.dialogue.next,'ACK');
    assert.match(result.assistantMessage,/Pregled još nije spreman/);
    assert.doesNotMatch(result.assistantMessage,/zabeležen|sačuvan|objavlj|odgovarajuću kategoriju/);
    assert.equal(result.proposals,facts);
  });
  await t.test('unresolved ordinary acknowledgements remain honest',()=>{
    for(const message of ['Detalji zadatka su zabeleženi u odgovarajuću kategoriju.','Sve je spremno.','Opis ostaje u nacrtu.']) {
      const result=guard(need('ACK',message),null,null);
      assert.match(result.assistantMessage,/Pregled još nije spreman/);
      assert.equal(result.proposals,facts);
    }
  });
  await t.test('worker draft patch is retained without claiming a saved profile',()=>{
    const patch={skills:['Fizička pomoć pri selidbi']};
    const result=guard({assistantMessage:'Vaš profil je sačuvan.',safety:'ALLOW',patch},null,null);
    assert.equal(result.patch,patch);
    assert.match(result.assistantMessage,/Pregled još nije spreman/);
    assert.equal(Object.hasOwn(result,'dialogue'),false);
  });
  await t.test('specific validated work distinction takes precedence',()=>{
    const question='Nudite li samo nošenje stvari ili i prevoz svojim vozilom?';
    const result=guard(need(),{clarifications:[{ambiguityPrompt:question}]},null);
    assert.equal(result.assistantMessage,question);
    assert.equal(result.dialogue.next,'CLARIFY');
    assert.equal(result.dialogue.questionKey,'NONE');
    assert.equal(result.proposals,facts);
  });
  await t.test('a question mark or ANSWER cannot bypass the existing premature claim guard',()=>{
    for(const message of ['Profil je sačuvan. Koji je sledeći korak?','Pregled je spreman. Kada Vam odgovara?',
      'Профил је активиран. Желите ли још нешто?','Zadatak je objavljen.']) {
      for(const next of ['ASK','ANSWER','ACK']) {
        const source=need(next,message), result=guard(source,null,null);
        assert.notEqual(result.assistantMessage,message);
        assert.equal(result.dialogue.next,'ACK'); assert.equal(result.proposals,facts);
      }
      const worker={safety:'ALLOW',patch:{skills:['Lektura']},assistantMessage:message};
      const result=guard(worker,null,null);
      assert.notEqual(result.assistantMessage,message); assert.equal(result.patch,worker.patch);
    }
    const ordinary=need('ANSWER','Objava zahteva Vašu potvrdu. Da li želite dodatno objašnjenje?');
    assert.equal(guard(ordinary,null,null),ordinary);
  });
  await t.test('ordinary missing-business-fact question survives',()=>{
    const source=need('ASK','Kada Vam je potrebna pomoć?');
    assert.equal(guard(source,null,null),source);
  });
  await t.test('Worker names one truly unconfirmed legacy service without changing facts or granting review',()=>{
    const patch={skills:['Kurirske dostave','Izrada prezentacija']};
    const result=guard({assistantMessage:'Sve je spremno.',safety:'ALLOW',patch},{
      unresolvedServices:['Kurirske dostave'],unconfirmedModeServices:['Kurirske dostave'],
    },{proposals:[{service:'Izrada prezentacija',mode:'REMOTE'}]});
    assert.equal(result.assistantMessage,'Da li uslugu „Kurirske dostave“ pružate na lokaciji, onlajn ili na oba načina?');
    assert.equal(result.patch,patch);
    assert.equal(result.safety,'ALLOW');
    assert.equal(Object.hasOwn(result,'dialogue'),false);
  });
  await t.test('an old unconfirmed service never takes over the model\'s own question about a new one (WI-30 probe 06.12)',()=>{
    const patch={skills:['Električarski radovi','Prevođenje']};
    const own='Prevođenje radite onlajn. Koje jezike prevodite?';
    const built={unresolvedServices:['Električarski radovi'],unconfirmedModeServices:['Električarski radovi']};
    const kept=guard({assistantMessage:own,safety:'ALLOW',patch},built,null);
    assert.equal(kept.assistantMessage,own);
    assert.equal(kept.patch,patch);
    // Once the model has nothing to ask, the mode question comes, exactly once per turn.
    const asked=guard({assistantMessage:'Zabeležio sam.',safety:'ALLOW',patch},built,null);
    assert.equal(asked.assistantMessage,'Da li uslugu „Električarski radovi“ pružate na lokaciji, onlajn ili na oba načina?');
    // A readiness claim with a question mark is still not the model's own real question.
    const claim=guard({assistantMessage:'Sve je spremno za pregled. Želite li da objavite?',safety:'ALLOW',patch},built,null);
    assert.match(claim.assistantMessage,/Električarski radovi/);
  });
  await t.test('known modes with a technical failure never become a repeated modes question',()=>{
    const source={assistantMessage:'Sve je spremno.',safety:'ALLOW',patch:{}};
    for(const code of ['WORKER_MODE_REQUEST_INVALID','PROVIDER_INVALID_DECISION','WORKER_SERVICE_MODE_SET_INCOMPLETE']){
      const result=guard(source,{failures:[{code,service:'Lektura'}],unresolvedServices:['Lektura'],unconfirmedModeServices:[]},null);
      assert.match(result.assistantMessage,/Pregled još nije spreman/);
      assert.doesNotMatch(result.assistantMessage,/na lokaciji|onlajn/);
    }
  });
  await t.test('complete Worker semantic proposals acknowledge conversation data without predicting SQL readiness or profile Save',()=>{
    const source={...need(),patch:{skills:['Kurirske dostave','Lektura']}};
    const built={clarifications:[],failures:[],unconfirmedModeServices:[],unresolvedServices:['Kurirske dostave','Lektura']};
    const plan={proposals:[{service:'Kurirske dostave',action:'REUSE_EXISTING'},{service:'Lektura',action:'EXTEND_MODE'}]};
    const result=guard(source,built,plan);
    assert.equal(result.assistantMessage,'U redu, zabeležio sam 🙂 Ako želite još nešto da dodate ili promenite, slobodno recite.');
    assert.equal(result.dialogue.next,'ACK');
    assert.equal(result.patch,source.patch);assert.equal(result.proposals,facts);assert.equal(result.safety,'ALLOW');
    assert.doesNotMatch(result.assistantMessage,/profil|sprem|objavljen|aktiviran/);
    const answer={...source,assistantMessage:'Objavljivanje zahteva Vašu potvrdu.',dialogue:{...source.dialogue,next:'ANSWER'}};
    assert.equal(guard(answer,built,plan),answer);
  });
  await t.test('pending catalog resolution keeps an honest Gemini reply even when its proposed step was REVIEW',()=>{
    const patch={skills:['Kurirske dostave']};
    const source={...need('REVIEW','Razumem, želite da nudite kurirske dostave. Ako želite, recite mi još nešto o načinu rada.'),patch};
    const built={clarifications:[],failures:[],unconfirmedModeServices:[],unresolvedServices:['Kurirske dostave']};
    const plan={proposals:[{service:'Kurirske dostave',action:'REUSE_EXISTING'}]};
    const result=guard(source,built,plan);
    assert.equal(result.assistantMessage,source.assistantMessage);
    assert.equal(result.dialogue.next,'ACK');
    assert.equal(result.patch,patch);
    assert.equal(result.proposals,source.proposals);
    const falseClaim=guard({...source,assistantMessage:'Profil je sačuvan. Pregled je spreman.'},built,plan);
    assert.notEqual(falseClaim.assistantMessage,'Profil je sačuvan. Pregled je spreman.');
    assert.equal(falseClaim.dialogue.next,'ACK');
  });
  await t.test('missing service plan or an actual validation failure cannot become a saved-data acknowledgement',()=>{
    const built={clarifications:[],failures:[],unconfirmedModeServices:[],unresolvedServices:['Kurirske dostave','Lektura']};
    const plan={proposals:[{service:'Kurirske dostave',action:'REUSE_EXISTING'},{service:'Lektura',action:'REUSE_EXISTING'}]};
    for(const [b,p] of [[built,null],[built,{proposals:plan.proposals.slice(0,1)}],
      [{...built,failures:[{code:'PROVIDER_INVALID_DECISION'}]},plan],
      [built,{proposals:plan.proposals.map(p=>({...p,action:'CREATE_CHILD'}))}]]){
      const result=guard(need(),b,p);
      assert.match(result.assistantMessage,/Pregled još nije spreman/);
      assert.doesNotMatch(result.assistantMessage,/Ako želite još nešto da dodate ili promenite/);
    }
  });
  await t.test('a direct explanation is not replaced by classification status',()=>{
    const source=need('ANSWER','Vaš zadatak se objavljuje tek kada Vi potvrdite pregled.');
    assert.equal(guard(source,null,null),source);
  });
  await t.test('a present plan does not hide unresolved or rejected services',()=>{
    for(const built of [{failures:['NO_MATCH']},{unresolvedServices:['Fizička pomoć']},{clarifications:[{ambiguityPrompt:'Da li nosite stvari?'}]}]) {
      const result=guard(need(),built,{catalogVersion:3,proposals:[{}],anchors:[]});
      assert.notEqual(result.dialogue.next,'REVIEW');
      assert.equal(result.proposals,facts);
    }
  });
  await t.test('complete plan and safety holds remain unchanged',()=>{
    const source=need();
    assert.equal(guard(source,{clarifications:[],failures:[],unresolvedServices:[]},{proposals:[{}]}),source);
    for(const safety of ['REVIEW','BLOCK']) {
      const held={...source,safety};
      assert.equal(guard(held,null,null),held);
    }
  });
});

test('NEED: independent acknowledgement is not a claim of readiness',async()=>{
  const {withUnresolvedSinglePassReply:guard}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const facts=[{key:'need.price_rsd',value:3000}];
  const options={allowOrdinaryNeedAcknowledgement:true};
  const make=(assistantMessage,next='ACK')=>({assistantMessage,safety:'ALLOW',proposals:facts,stepChecked:true,dialogue:{next,questionKey:'NONE'}});
  for(const message of ['Važi, potvrdili ste budžet od 3.000 dinara.','Termin je zabeležen.','Još treba da potvrdite tačku na mapi, a pregled se zatim pojavljuje sam.','Да, цена остаје 3.000 динара.']){
    const turn=make(message);assert.equal(guard(turn,null,null,'Prenos kutija','',options),turn);
  }
  for(const message of ['Sve je spremno za objavljivanje.','Pregled je spreman.','Nacrt je pripremljen.','Преглед је спреман.','Задатак је објављен.','Kategorija je potvrđena.']){
    const turn=make(message);const result=guard(turn,null,null,'Prenos kutija','',options);
    assert.notEqual(result.assistantMessage,message);assert.equal(result.proposals,facts);
  }
  const review=make('Hvala, imam sve potrebne podatke.','REVIEW');
  assert.notEqual(guard(review,null,null,'Prenos kutija','',options).assistantMessage,review.assistantMessage);
  const changed=make('Razumem, potrebna je maketa.');
  assert.notEqual(guard(changed,null,null,'Izrada maketa').assistantMessage,changed.assistantMessage);
  const question={clarifications:[{ambiguityPrompt:'Da li je potreban i prevoz?'}]};
  assert.equal(guard(make('U redu.'),question,null,'Prenos kutija','',options).assistantMessage,'Da li je potreban i prevoz?');
});

test('NEED: unchanged work states the server next step, never an unchecked classification claim (a01, DEV v247)',async()=>{
  const {withUnresolvedSinglePassReply:guard}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const facts=[{key:'need.title',value:'Dostava pljeskavice'}];
  const review={assistantMessage:'Zabeležio sam dostavu za sutra. Možete označiti tačne lokacije na mapi i pogledati pripremljeni pregled zadatka.',
    safety:'ALLOW',proposals:facts,stepChecked:true,dialogue:{next:'REVIEW',questionKey:'NONE'}};
  const nextStep='Hvala, to već imam 🙂 Sledeći korak je mesto na mapi: označite ga i potvrdite, a pregled zadatka se zatim pojavljuje sam.';
  const unchanged={allowOrdinaryNeedAcknowledgement:true,stateReply:nextStep};
  const said=guard(review,null,null,'Potrčko i brza međugradska dostava','',unchanged);
  assert.equal(said.assistantMessage,nextStep);
  assert.equal(said.dialogue.next,'ACK');
  assert.equal(said.proposals,facts);
  // Without a pending map step the Edge cannot know the classification state (AI-9.1); the existing wording stays
  // (DEV 9204e07e: no decision in any turn, so "still checking" is true there).
  for(const options of [{allowOrdinaryNeedAcknowledgement:true},{}]){
    const plain=guard(review,null,null,'Potrčko i brza međugradska dostava','',options);
    assert.match(plain.assistantMessage,/Vrstu posla još proveravamo/);assert.equal(plain.dialogue.next,'ACK');
  }
  // A real clarification question and a held safety turn still win over any state reply.
  const question={clarifications:[{ambiguityPrompt:'Da li je potreban i prevoz?'}]};
  assert.equal(guard(review,question,null,'Prenos kutija','',unchanged).assistantMessage,'Da li je potreban i prevoz?');
  const held={...review,safety:'REVIEW'};
  assert.equal(guard(held,null,null,'Prenos kutija','',unchanged),held);
  // An ordinary ACK on unchanged work stays the model's own reply (AI-9.1).
  const ack={...review,assistantMessage:'Važi, cena ostaje 5.000 dinara.',dialogue:{next:'ACK',questionKey:'NONE'}};
  assert.equal(guard(ack,null,null,'Prenos kutija','',unchanged),ack);
});
