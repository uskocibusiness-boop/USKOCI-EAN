'use strict';
// WI-21 client: every terminal Dogovor command sends the terms version the person was shown, a newer server version comes
// back as a readable refusal (never "ne znamo"), and nothing is sent without a version. Only the Supabase transport and the
// session are stubbed; the real service, receipt decoder and error maps run.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { createHarness, ROOT } = require('./ux-component-harness.cjs');
const ID = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const REQ = ID(1), AGR = ID(3);
const read = p => fs.readFileSync(path.join(ROOT, p), 'utf8');

function load(answer) {
  const calls = [];
  const session = { user: { id: REQ }, accountRevision: 1 };
  const transport = {
    auth: { getUser: async () => ({ data: { user: session.user }, error: null }) },
    rpc: (name, args) => { const call={name,args}; calls.push(call); const response=Promise.resolve(answer(name,args)); return Object.assign(response,{abortSignal(signal){call.signal=signal;return response;}}); },
  };
  const h = createHarness({
    'src/data/supabaseClient.ts': { supabaseKlijent: () => transport, supabase: transport },
    'src/store/sesija.ts': { sesijaSada: () => session, koristiSesiju: () => session },
  });
  return { calls, session, account: { accountId: REQ, accountRevision: 1 }, svc: h.load('src/data/agreementClientService.ts'),
    completion: h.load('src/data/agreementCompletion.ts') };
}
const stale = () => ({ data: null, error: { message: 'STALE_REVIEW_REQUIRED', code: 'P0001', details: '3' } });
const STALE_COPY = 'Uslovi Dogovora su se u međuvremenu promenili. Pogledajte važeće uslove pa pokušajte ponovo.';

test('each of the four commands sends exactly the shown terms version', async () => {
  const h = load(name => name === 'rpc_mark_work_done' ? { data: '2026-12-06T10:00:00.000Z', error: null }
    : name === 'rpc_confirm_completion' ? { data: { agreementId: AGR, state: 'COMPLETED', completedAt: '2026-12-04T10:00:00.000Z', idempotentReplay: true, authoritative: true }, error: null }
      : name === 'rpc_report_problem' ? { data: { agreementId: AGR, problemOpenedAt: '2026-12-04T10:00:00.000Z', problemOpenedBy: REQ, idempotentReplay: false, noAutomaticFaultOrDebt: true, authoritative: true }, error: null }
        : { data: null, error: null });
  await h.svc.agreementChangeService.cancel(AGR, ' Ne mogu tada ', 2, h.account);
  await h.svc.agreementClientService.oznaciZavrsetak(AGR, 2);
  await h.svc.agreementClientService.potvrdiZavrsetak(AGR, 2);
  await h.svc.agreementProblemService.submit(AGR, 'Nije došao', 2, h.account);
  const sent = Object.fromEntries(h.calls.filter(c => c.name !== 'rpc_get_agreement_workspace').map(c => [c.name, c.args]));
  assert.deepEqual(sent.rpc_cancel_agreement, { p_agreement_id: AGR, p_reason: 'Ne mogu tada', p_expected_terms_version: 2 });
  assert.deepEqual(sent.rpc_mark_work_done, { p_agreement_id: AGR, p_expected_terms_version: 2 });
  assert.deepEqual(sent.rpc_confirm_completion, { p_agreement_id: AGR, p_expected_terms_version: 2 });
  assert.deepEqual(sent.rpc_report_problem, { p_agreement_id: AGR, p_narrative: 'Nije došao', p_expected_terms_version: 2 });
});

test('a stale version is a known, readable refusal in every command, not an unknown outcome', async () => {
  const h = load(stale);
  const results = [
    await h.svc.agreementChangeService.cancel(AGR, 'Razlog', 2, h.account),
    await h.svc.agreementClientService.oznaciZavrsetak(AGR, 2),
    await h.svc.agreementClientService.potvrdiZavrsetak(AGR, 2),
    await h.svc.agreementProblemService.submit(AGR, 'Opis', 2, h.account),
  ];
  for (const r of results) { assert.equal(r.ok, false); assert.equal(r.kod, 'STALE_REVIEW_REQUIRED'); assert.equal(r.poruka, STALE_COPY); }
  assert.equal(h.svc.knownAgreementChangeRefusal('STALE_REVIEW_REQUIRED'), true, 'the actions controller settles it as REJECTED and offers the fresh read');
  assert.equal(h.svc.knownProblemRefusal('STALE_REVIEW_REQUIRED'), true);
  assert.equal(h.completion.completionDenial('STALE_REVIEW_REQUIRED'), STALE_COPY);
});

test('without a valid version nothing is sent', async () => {
  const h = load(() => assert.fail('no RPC may run'));
  for (const v of [undefined, null, 0, -1, 1.5, '2']) {
    assert.equal((await h.svc.agreementChangeService.cancel(AGR, 'Razlog', v, h.account)).ok, false);
    assert.equal((await h.svc.agreementClientService.oznaciZavrsetak(AGR, v)).ok, false);
    assert.equal((await h.svc.agreementClientService.potvrdiZavrsetak(AGR, v)).ok, false);
    assert.equal((await h.svc.agreementProblemService.submit(AGR, 'Opis', v, h.account)).ok, false);
  }
  assert.equal(h.calls.length, 0);
});

test('the screens pass the version the person actually looked at', () => {
  const screen = read('src/app/dogovor/[id].tsx');
  // Completion: the version on the confirmed review, captured before the review is consumed.
  assert.match(screen, /const shownVersion = completionReview!\.agreement\.verzija;\n    closeCompletionReview\(\);\n    void complete\(shownVersion\)/);
  assert.match(screen, /worker \? izvor\.oznaciZavrsetak\(id, shownVersion\) : izvor\.potvrdiZavrsetak\(id, shownVersion\)/);
  assert.match(screen, /agreementProblemService\.submit\(id, narrative, dogovor\.verzija, \{ accountId, accountRevision \}\)/);
  // Cancel: the version inside the journaled command, so a retry is the same whole command (same payload hash).
  const controller = read('src/ui/agreements/AgreementActionsController.ts');
  assert.match(controller, /this\.service\.cancel\(command\.agreementId, command\.reason, command\.version, this\.deps\.account\)/);
  assert.match(read('src/ui/agreements/agreementActionsModel.ts'), /c\.kind === 'CANCEL' \? c\.version/);
});

test('decline: the retry key belongs to the whole command, so a refreshed application gets a new key', async () => {
  const hub = read('src/ui/agreements/AgreementTaskHub.tsx');
  assert.match(hub, /const command = `\$\{c\.prijavaId\}:\$\{c\.potrebaRevizija\}:\$\{c\.verzija\}`;\n    const requestId = declineIds\.current\.get\(command\)/);
  assert.doesNotMatch(hub, /declineIds\.current\.(get|set|delete)\(c\.prijavaId/, 'the old per-application key reused one id for a changed command');
  // Defensive: if a stale key still reaches the server, the person reads "refresh", not "we do not know".
  const session = { user: { id: REQ }, accountRevision: 1 };
  const { declineApplication } = createHarness({
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({ rpc: async () => ({ data: null, error: { message: 'IDEMPOTENCY_KEY_REUSED' } }) }) },
    'src/store/sesija.ts': { sesijaSada: () => session, koristiSesiju: () => session },
  }).load('src/data/applicationDeclineClientService.ts');
  const r = await declineApplication({ prijavaId: AGR, potrebaRevizija: 2, verzija: 3, clientRequestId: 'odbijanje-12345678' });
  assert.equal(r.kod, 'IDEMPOTENCY_KEY_REUSED'); assert.match(r.poruka, /Osvežite prijave/);
});

test('worker completion accepts only a real server instant and never replays an unknown write',async()=>{
 for(const value of [null,true,123,'','tomorrow','2026-02-29T10:00:00Z','2026-12-07T25:00:00Z']){
  const h=load(()=>({data:value,error:null}));
  const r=await h.svc.agreementClientService.oznaciZavrsetak(AGR,2);
  assert.equal(r.ok,false);assert.equal(r.kod,'COMPLETION_RECEIPT_INVALID');assert.equal(h.calls.length,1);
  assert.ok(h.calls[0].signal instanceof AbortSignal);
 }
 const h=load(()=>({data:'2026-12-08T10:00:00Z',error:null}));
 assert.deepEqual(await h.svc.agreementClientService.oznaciZavrsetak(AGR,2),{ok:true,podatak:{rokPotvrdeIso:'2026-12-08T10:00:00Z'}});
});
test('both completion actions discard an old account generation without replay',async()=>{
 for(const worker of [true,false]){
  let resolve;const answer=new Promise(r=>{resolve=r});
  const h=load(()=>answer);
  const pending=worker?h.svc.agreementClientService.oznaciZavrsetak(AGR,2):h.svc.agreementClientService.potvrdiZavrsetak(AGR,2);
  assert.equal(h.calls.length,1);assert.ok(h.calls[0].signal instanceof AbortSignal);
  h.session.accountRevision++;
  resolve({data:worker?'2026-12-08T10:00:00Z':{agreementId:AGR,state:'COMPLETED',completedAt:'2026-12-07T10:00:00Z',idempotentReplay:false,authoritative:true},error:null});
  const r=await pending;
  assert.equal(r.ok,false);assert.equal(r.kod,'AUTH_ACCOUNT_CHANGED');assert.equal(h.calls.length,1);
 }
});

test('decline uses one owned receipt and never accepts a foreign application or late prior-session response',async()=>{
 const session={user:{id:REQ},accountRevision:1},calls=[];
 let reply={data:{authoritative:true,status:'NOT_SELECTED',responseId:AGR},error:null};
 const h=createHarness({'src/store/sesija.ts':{sesijaSada:()=>session},
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>({rpc:(name,args)=>{
   const call={name,args};calls.push(call);const response=Promise.resolve(reply);
   return Object.assign(response,{abortSignal(signal){call.signal=signal;return response;}});
  }})}});
 const {declineApplication}=h.load('src/data/applicationDeclineClientService.ts');
 const command={prijavaId:AGR,potrebaRevizija:2,verzija:3,clientRequestId:'odbijanje-12345678'};
 assert.equal((await declineApplication(command)).ok,true);
 assert.ok(calls[0].signal instanceof AbortSignal);
 reply={data:{authoritative:true,status:'NOT_SELECTED',responseId:REQ},error:null};
 assert.equal((await declineApplication(command)).kod,'DECLINE_UNCONFIRMED');
 let resolve;reply=new Promise(r=>{resolve=r});
 const pending=declineApplication(command);session.accountRevision++;
 resolve({data:{authoritative:true,status:'NOT_SELECTED',responseId:AGR},error:null});
 assert.equal((await pending).kod,'AUTH_ACCOUNT_CHANGED');assert.equal(calls.length,3);
 assert.equal((await declineApplication({...command,clientRequestId:null})).kod,'DECLINE_INVALID');
 assert.equal(calls.length,3);
});
test('cancellation batches cannot cross an account generation even without explicit scope',async()=>{
 const session={user:{id:REQ},accountRevision:1},calls=[];
 let resolve;const reply=new Promise(r=>{resolve=r});
 const h=createHarness({'src/store/sesija.ts':{sesijaSada:()=>session},
 'src/data/supabaseClient.ts':{supabaseKlijent:()=>({rpc:(name,args)=>{
  calls.push({name,args});return reply;
 }})}});
 const service=h.load('src/data/agreementCancellationClientService.ts').agreementCancellationService;
 const ids=Array.from({length:101},(_,i)=>ID(100+i));
 const pending=service.read(ids);
 assert.equal(calls.length,1);assert.equal(calls[0].args.p_agreement_ids.length,100);
 session.accountRevision++;
 resolve({data:{schema:'AGREEMENT_CANCELLATION_V1',items:[],asOf:'2026-12-07T12:00:00Z',authoritative:true},error:null});
 assert.equal((await pending).kod,'AUTH_ACCOUNT_CHANGED');assert.equal(calls.length,1);
});
