'use strict';
          const test=require('node:test');
          const assert=require('node:assert/strict');
          const fs=require('node:fs'),path=require('node:path');
          const root=path.resolve(__dirname,'..');
          const exists=p=>fs.existsSync(path.join(root,p));
          test('app has both real AI interview routes',()=>{
            for(const p of ['src/app/(app)/nova.tsx','src/app/(app)/profil/razgovor.tsx',
              'src/ui/aiFirst/AiConversationShell.tsx','src/ui/v2/IntakePresentation.tsx'])
              assert.ok(exists(p),p);
          });
          test('one shared service handoff contract exists for both client and Edge',()=>{
            const client=fs.readFileSync(path.join(root,'src/contracts/serviceHandoff.ts'),'utf8');
            assert.ok(client.includes("from '../../supabase/functions/_shared/serviceHandoff.mjs'"));
            assert.ok(exists('supabase/functions/_shared/serviceHandoff.mjs'));
          });
          test('both Edge interview entrypoints are retained',()=>{
            for(const p of ['supabase/functions/uskoci-ai-interview/index.ts',
              'supabase/functions/uskoci-worker-interview/index.ts'])assert.ok(exists(p),p);
          });
          test('canonical database migration history is still present',()=>{
            const dir=path.join(root,'supabase/migrations');
            assert.equal(fs.readdirSync(dir).filter(x=>x.endsWith('.sql')).length>100,true);
          });
          test('app entry generation inputs and the QA APK workflow guard are kept',()=>{
            for(const p of ['scripts/verify-qa-apk-workflow.cjs','scripts/sync-entry-reference-assets.cjs',
              'assets/brand/reference-entry/provenance.json','vendor/decode-uri-component-compat/package.json'])
              assert.ok(exists(p),p);
          });
          test('runtime does not import QA SQL corpora or withdrawn product source',()=>{
            for(const p of ['src/data/__tests__','src/designLab','jest.config.cjs',
              'docs/product/USKOCI_PRODUCT_UX_MASTER.md'])
              assert.equal(exists(p),false,p);
            // Proofs and reviewed DEV operations now belong in source control; they must stay out of app/Edge imports.
            const forbidden=/\b(?:from\s*|require\s*\(|import\s*\()\s*['"][^'"]*(?:supabase\/(?:proofs|candidates|operations)|docs\/continuation)/;
            const walk=dir=>{for(const entry of fs.readdirSync(dir,{withFileTypes:true})){
              const full=path.join(dir,entry.name);
              if(entry.isDirectory())walk(full);
              else if(/\.[cm]?[jt]sx?$/.test(entry.name))assert.doesNotMatch(fs.readFileSync(full,'utf8'),forbidden,full);
            }};
            for(const dir of ['src','supabase/functions'])walk(path.join(root,dir));
            for(const p of ['docs/plan/CODEX_PLAN_RADA.md','AGENTS.md'])
              assert.ok(exists(p),p);
          });
          test('normal product screens keep active visual resources',()=>{
            for(const p of ['assets/illustrations/natural-v1/home.webp',
              'assets/illustrations/uskoci-clock-v1.png',
              'assets/illustrations/uskoci-messages-v2.png'])
              assert.ok(exists(p),p);
          });
          test('AI timing distinguishes active phases without logging private text',async()=>{
            const {measureAiPhase}=await import('../supabase/functions/_shared/aiPhaseTiming.mjs');
            const phases=['NEED_FULL_CATALOG','WORKER_FULL_CATALOG','NEED_TAXONOMY_VALIDATE','WORKER_TAXONOMY_VALIDATE'];
            const original=console.info, logs=[];
            console.info=(...args)=>logs.push(args);
            try {
              const value={private:'PRIVATE_RESULT'}, error=new Error('PRIVATE_ERROR');
              for(const phase of phases)assert.equal(await measureAiPhase(phase,async()=>value),value);
              await assert.rejects(measureAiPhase('PRIVATE_PROMPT',async()=>{throw error;}),e=>e===error);
              assert.deepEqual(logs.map(row=>row[1]),[...phases,'UNKNOWN']);
              assert.ok(logs.every(row=>row.length===4&&row[0]==='AI_PHASE_MS'&&Number.isFinite(row[2])&&row[2]>=0));
              assert.equal(logs.at(-1)[3],'FAILED');
              assert.equal(JSON.stringify(logs).includes('PRIVATE_'),false);
            } finally {console.info=original;}
          });


// WI-01 (F-003/FA-018): check the relay callbacks by object properties of the one WORKER provider call, not by
// textual adjacency. A harmless reorder passes; a missing callback fails (negative control below).
function workerProviderCallBindsRelay(source){
  const calls=[];
  for(let at=source.indexOf('streamGeminiTask({');at>=0;at=source.indexOf('streamGeminiTask({',at+1)){
    let depth=0,end=-1;
    for(let i=at+'streamGeminiTask('.length;i<source.length;i++){
      if(source[i]==='{')depth++; else if(source[i]==='}'&&--depth===0){end=i;break;}
    }
    if(end>0)calls.push(source.slice(at,end+1));
  }
  const worker=calls.filter(call=>call.includes("purpose:'WORKER'"));
  return worker.length===1&&/[{,\s]onText:relay\.onText\s*[,}]/.test(worker[0])&&/[{,\s]onTextComplete:relay\.onTextComplete\s*[,}]/.test(worker[0]);
}

test('voice retry requires a retained send intent',async()=>{
  const ts=require('typescript');
  const source=fs.readFileSync(path.join(root,'src/features/voiceMessages/voiceMessageComposer.ts'),'utf8');
  const js=ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
  const mod={exports:{}};
  new Function('module','exports','require',js)(mod,mod.exports,id=>{
    if(id==='./voiceCopy')return {VOICE_ERROR_COPY:{UPLOAD_UNCONFIRMED:'Proverite stanje.'}};
    throw new Error('UNEXPECTED_VOICE_IMPORT:'+id);
  });
  function make(newRequestId,save){
    const lease=()=>{};lease.isCurrent=()=>true;
    return mod.exports.createVoiceMessageComposer({
      accountId:'00000000-0000-4000-8000-000000000001',accountRevision:1,
      agreementId:'00000000-0000-4000-8000-000000000002',isCurrent:()=>true,
      agreement:()=>({version:1,writable:true}),
      recorder:{requestPermission:async()=> 'granted',start:async()=>{},
        stop:async()=>({uri:'local-recording',durationMs:1200}),cancel:async()=>{},onInterrupted:()=>()=>{}},
      player:{stop:async()=>{},release:async()=>{}},
      files:{remove:async()=>{},read:async()=>new ArrayBuffer(64)},
      arbiter:{claim:async()=>lease},
      uploads:{upload:async()=>{throw Error('UNEXPECTED_UPLOAD');},list:async()=>{throw Error('UNEXPECTED_LIST');},
        read:async()=>{throw Error('UNEXPECTED_READ');},cancel:async()=>{throw Error('UNEXPECTED_CANCEL');}},
      journal:{load:async()=>[],save,clear:async()=>{}},
      outbox:{getSnapshot:()=>({capturing:false,entries:[]}),sendVoice:async()=>{}},
      newRequestId,timers:{setInterval:()=>1,clearInterval:()=>{}}
    });
  }
  for(const [newId,save,shouldRetry] of [
    [()=>{throw Error('NO_KEY');},async()=>{},false],
    [()=> '00000000-0000-4000-8000-000000000003',async()=>{throw Error('STORAGE_DOWN');},true]
  ]){
    const voice=make(newId,save);
    await voice.start();assert.equal(voice.getSnapshot().phase,'recording');
    await voice.stop();assert.equal(voice.getSnapshot().phase,'review');
    await voice.send();assert.equal(voice.getSnapshot().phase,'failed');
    assert.equal(voice.getSnapshot().canRetry,shouldRetry);
    await voice.dispose();
  }
});

test('signed task readiness follows the server handoff projection',async t=>{
  const ts=require('typescript'),mod={exports:{}};
  const source=fs.readFileSync(path.join(root,'src/features/ai/intake/intakeReviewReadiness.ts'),'utf8');
  const js=ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
  // Use the actual pure execution-scope owner; the fixture supplies a completed
  // physical pin projection without pulling in provider/transport/native code.
  const locationModules = new Map();
  // The place rules shared with the NEED Edge function (owner, 06.12.2026); import-free at run time.
  const loadPlace = () => {
    const module = { exports: {} };
    const input = fs.readFileSync(path.join(root, 'src/contracts/placeReadiness.ts'), 'utf8');
    new Function('module','exports',ts.transpileModule(input,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText)(module,module.exports);
    return module.exports;
  };
  const loadLocation = name => {
    if (locationModules.has(name)) return locationModules.get(name);
    const module = { exports: {} };
    const input = fs.readFileSync(path.join(root, 'src/lib', name + '.ts'), 'utf8');
    const output = ts.transpileModule(input, {compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
    new Function('module','exports','require',output)(module,module.exports,spec=>{
      if (spec==='./market'||spec==='./publicGrid') return loadLocation(spec.slice(2));
      if (spec==='../contracts/placeReadiness') return loadPlace();
      throw Error('UNEXPECTED_LOCATION_IMPORT:'+spec);
    });
    locationModules.set(name,module.exports);
    return module.exports;
  };
  const {needExecutionScopes}=loadLocation('location');
  new Function('module','exports','require',js)(mod,mod.exports,id=>{
    if(id==='../../../contracts/workerProviderCapacityReview')return {WORKER_PROVIDER_CAPACITY_POLICY:'SIGNED_PROVIDER_CAPACITY_V1'};
    if(id==='../../../data/reviewFactProblem')return {reviewFactProblem:()=>null};
    if(id==='../../../ui/v2/draftSummary')return {completeDraftProposal:()=>true};
    if(id==='../../../lib/location')return {normalizeNeedLocation:v=>v?.geography?v:null,pointsMissing:()=>({total:1,done:1}),needExecutionScopes};
    throw Error('UNEXPECTED_READINESS_IMPORT:'+id);
  });
  const now=Date.parse('2026-11-04T12:00:00Z');
  function fixture(mode='STATIONARY'){
    const facts=[['need.task_country_code','RS'],['need.task_geography',mode==='REMOTE'?{mode}:{mode,start:{city:'Novi Sad'}}],
      ['need.title','Popravka stolice'],['need.description','Popravka drvene stolice'],['need.category','Popravka nameštaja'],
      ['need.price_mode','MY_PRICE'],['need.price_rsd',3000],['need.people_needed',1],['need.schedule_kind','FLEXIBLE'],
      ['need.handoff',{required:true,localExchange:{countryCode:'RS',city:'Novi Sad'}}]]
      .map(([key,value],i)=>({id:String(i),key,value,status:'CONFIRMED',privacyClass:'PUBLIC'}));
    const conversation={conversationId:'conversation-a',status:'OPEN',safety:'ALLOW',facts,messages:[]};
    const review={conversationId:conversation.conversationId,canAccept:true,safety:'ALLOW',classificationState:'READY',
      missingRequired:[],expiresAt:'2026-11-04T12:15:00Z',
      publicProjection:structuredClone(facts.filter(f=>mode==='REMOTE'||f.key!=='need.handoff')),ownerPrivateProjection:[],
      location:{taskCountryCode:'RS',geography:structuredClone(facts[1].value),exactAddress:null,accessNotes:null,resolvedLocation:null}};
    return {conversation,review};
  }
  const ready=({conversation,review})=>mod.exports.taskReviewReady(review,conversation,now);
  await t.test('on-site mode correction does not get stuck on the previous handoff',()=>assert.equal(ready(fixture()),true));
  await t.test('remote handoff must remain visible',()=>{
    const f=fixture('REMOTE');assert.equal(ready(f),true);
    f.review.publicProjection=f.review.publicProjection.filter(x=>x.key!=='need.handoff');assert.equal(ready(f),false);
  });
  await t.test('remote handoff changes invalidate the review',()=>{
    const f=fixture('REMOTE');f.review.publicProjection.find(x=>x.key==='need.handoff').value={required:false};assert.equal(ready(f),false);
  });
  await t.test('price and geography mismatches still block review',()=>{
    const f=fixture();f.conversation.facts=f.conversation.facts.filter(x=>x.key!=='need.handoff');assert.equal(ready(f),true);
    f.review.publicProjection.find(x=>x.key==='need.price_rsd').value=4000;assert.equal(ready(f),false);
    f.review.publicProjection.find(x=>x.key==='need.price_rsd').value=3000;f.review.location.geography={mode:'REMOTE'};assert.equal(ready(f),false);
  });
  await t.test('on-site signed review cannot add an extra handoff',()=>{
    const f=fixture();f.review.publicProjection.push(structuredClone(f.conversation.facts.at(-1)));assert.equal(ready(f),false);
  });
  await t.test('expired, unclassified and unaccepted reviews stay blocked',()=>{
    for(const change of [{expiresAt:'2026-11-04T11:59:59Z'},{classificationState:'PENDING_CLASSIFICATION'},{canAccept:false}]){
      const f=fixture();Object.assign(f.review,change);assert.equal(ready(f),false);
    }
  });
  await t.test('comparison does not mutate facts or weaken the cache identity',()=>{
    const f=fixture(),before=structuredClone(f),key=mod.exports.taskReadinessKey(f.conversation);
    ready(f);assert.deepEqual(f,before);f.conversation.facts.at(-1).value={required:false};
    assert.notEqual(mod.exports.taskReadinessKey(f.conversation),key);
  });
});


test('Worker Gemini text reaches legacy clients only after completion; opted-in clients get a gated preview',()=>{
  const edge=fs.readFileSync(path.join(root,'supabase/functions/uskoci-worker-interview/index.ts'),'utf8');
  const transport=fs.readFileSync(path.join(root,'src/data/aiNeedTurnStream.ts'),'utf8');
  const shell=fs.readFileSync(path.join(root,'src/ui/aiFirst/AiConversationShell.tsx'),'utf8');
  const workerRoute=fs.readFileSync(path.join(root,'src/app/(app)/profil/razgovor.tsx'),'utf8');
  const needRoute=fs.readFileSync(path.join(root,'src/app/(app)/nova.tsx'),'utf8');
  assert.doesNotMatch(transport,/x-uskoci-worker-preview-stream/,'the client no longer requests provisional Worker text');
  assert.ok(edge.includes('x-client-info,x-uskoci-worker-preview-stream'),'legacy preflight remains compatible');
  assert.doesNotMatch(edge,/previewStream/,'the server has no pre-confirmation preview branch');
  assert.ok(edge.includes("const recordFirstText=createAiFirstTextRecorder('WORKER',startedAt);"),'provider chunks are measured internally');
  const relaySource=fs.readFileSync(path.join(root,'supabase/functions/_shared/assistantMessageStream.ts'),'utf8');
  assert.match(relaySource,/const gate = input\.enabled \? createProvisionalTextGate\(undefined,\s*input\.said\) : null;/);
  assert.match(edge,/const relay=createProvisionalTextRelay\(\{\s*enabled:wantsProvisional,said:provisionalUserEvidence\(context\.messages,input\.text\)/,'provisional text exists only behind the versioned opt-in and its gate');
  assert.ok(workerProviderCallBindsRelay(edge),'the WORKER provider call binds both relay callbacks');
  assert.equal(workerProviderCallBindsRelay(edge.replace('onTextComplete:relay.onTextComplete,','')),false,'negative control: a missing completion callback fails');
  const provider=edge.indexOf("const raw=await measureAiPhase('PROVIDER'");
  const completion=edge.indexOf("const completionRpc=",provider);
  const confirmedText=edge.indexOf("if(!wantsProvisional)send('text_delta',{text:completionOutput.assistantMessage})",completion);
  assert.ok(provider>=0 && completion>provider && confirmedText>completion,
    'the complete assistant message is emitted only after the authoritative completion path');
  const final=edge.indexOf("send('final',{turn,",completion);
  assert.ok(final>completion,'the final event follows authoritative completion');
  assert.ok(edge.includes("...(wantsIntent && intentHint ? {conversationIntent:intentHint} : {})"),
    'only opted-in clients receive advisory metadata beside the unchanged turn');
  assert.ok(workerRoute.includes('setStream(value=>value+delta)'));
  assert.ok(needRoute.includes('setStreamingText((prev) => prev + delta)'));
  assert.ok(shell.includes('testID="ai-stream-preview"'));
  assert.ok(!shell.includes('Odgovor u pripremi'));
});
