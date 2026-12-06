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
