'use strict';
// Owner decision 06.12.2026: the two interviews are independent; never transfer a draft.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const source=p=>fs.readFileSync(path.join(__dirname,'..',p),'utf8');
for(const [role,p] of [['NEED','src/app/(app)/nova.tsx'],['WORKER','src/app/(app)/profil/razgovor.tsx']]){
 test(role+' route has no role suggestion, text transfer or lexical pre-send diversion',()=>{
  const s=source(p);
  assert.doesNotMatch(s,/aiRoleHandoff|stageRoleHandoffText|takeRoleHandoffText|handoffToken|roleSuggestion|RoleSuggestion|roleSwitchPrompt|isExplicitWorkerOffer|oppositeInterviewDomain|onConversationIntent/);
  assert.doesNotMatch(s,role==='NEED'?/pathname:\s*['"]\/profil\/razgovor['"]/:/pathname:\s*['"]\/nova['"]/);
  assert.match(s,role==='NEED'?/aiNeedV2Izvor\.sendMessage\(/:/api\.send\(/);
 });
}
test('review/map affordances do not depend on role suggestions',()=>{
 const n=source('src/app/(app)/nova.tsx'),w=source('src/app/(app)/profil/razgovor.tsx'),ui=source('src/ui/v2/IntakePresentation.tsx');
 assert.match(n,/canReview=\{!!razgovorId/);assert.match(w,/footerAction=\{readyToReview&&writable/);
 assert.doesNotMatch(ui,/roleSwitchPrompt|Prenosi se samo Vaš tekst kao nacrt|Otvorite radni profil/);
});

test('retired role-transfer store and lexical client classifier are physically absent',()=>{
 for(const file of ['src/data/aiRoleHandoff.mjs','src/data/aiRoleHandoff.d.mts','src/data/aiRoleOfferConfirmation.ts'])
  assert.equal(fs.existsSync(path.join(__dirname,'..',file)),false,file);
 const contract=source('src/contracts/aiConversationIntent.ts');
 assert.doesNotMatch(contract,/oppositeInterviewDomain|AiRoleSuggestion/);
 const root=path.join(__dirname,'..','src');
 const walk=dir=>fs.readdirSync(dir,{withFileTypes:true}).flatMap(e=>e.isDirectory()?walk(path.join(dir,e.name)):/\.(?:[cm]?[jt]s|tsx|jsx)$/.test(e.name)?[path.join(dir,e.name)]:[]);
 assert.deepEqual(walk(root).filter(file=>/\b(?:aiRoleHandoff|stageRoleHandoffText|takeRoleHandoffText|isExplicitWorkerOffer|oppositeInterviewDomain|AiRoleSuggestion)\b/.test(fs.readFileSync(file,'utf8'))),[]);
});

test('fresh application receipt suggestion is account-owned, one-use, worker-only and never automatic',()=>{
 const ts=require('typescript'), file='src/data/aiCorrectionIntent.ts', js=ts.transpileModule(source(file),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
 const module={exports:{}},accountId='00000000-0000-4000-8000-000000000001',cid='00000000-0000-4000-8000-000000000002',owner={accountId,accountRevision:3};
 let session={user:{id:accountId},accountRevision:3};
 new Function('require','module','exports',js)(name=>{assert.equal(name,'../store/sesija');return {sesijaSada:()=>session};},module,module.exports);
 const {rememberApplicationServiceSuggestion:remember,takeAiCorrection:take}=module.exports;
 for(const value of ['', ' ', 'x'.repeat(161),'a\n b',null])assert.equal(remember(owner,value),null);
 const hint=remember(owner,'Lektura');assert.equal(hint.target,'worker.skills');assert.equal(hint.suggestedInput,'Želim da dodam uslugu: Lektura.');
 const contextual=remember(owner,'Selidbe',{taskTitle:'Selidba stana',executionScope:'ON_SITE'});
 assert.equal(contextual.suggestedInput,'Želim da dodam uslugu: Selidbe. Prijavio sam se na zadatak „Selidba stana“. Za prijavu sam izabrao rad na lokaciji.');
 assert.equal(remember(owner,'Lektura',{taskTitle:'x\n y',executionScope:'REMOTE'}).suggestedInput,
  'Želim da dodam uslugu: Lektura. Za prijavu sam izabrao rad na daljinu.');
 assert.equal(take(hint.token,owner,'task',cid),null);
 session={user:{id:accountId},accountRevision:4};assert.equal(take(hint.token,{...owner,accountRevision:4},'worker',cid),null);
 session={user:{id:accountId},accountRevision:3};assert.equal(take(hint.token,owner,'worker',cid),hint);assert.equal(take(hint.token,owner,'worker',cid),null);
 const apply=source('src/app/(app)/prilike/[id]/prijava.tsx');assert.match(apply,/rememberApplicationServiceSuggestion\(\{accountId,accountRevision\},service,\{/);
 assert.match(apply,/taskTitle:currentNeed\.naslov/);assert.match(apply,/executionScope:pending\?\.command\.executionScope/);
 const route=source('src/app/(app)/profil/razgovor.tsx');assert.match(route,/next.suggestedInput && !draftText.current && !pending.current/);
 const start=route.indexOf('const next=takeAiCorrection(correctionToken');const end=route.indexOf('const correctPart=',start);assert.doesNotMatch(route.slice(start,end),/api\.send\(|\bsubmit\(/);
});
