'use strict';
// Real submit/read adapters and ownership fences, with only RPC transport and
// the active account replaced. This is client contract evidence, not live RLS.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const ROOT = path.resolve(__dirname, '..');
const ID = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const ownerId = ID(1), needId = ID(2), profileId = ID(3), responseId = ID(4);
const command = (patch = {}) => ({ potrebaId: needId, potrebaRevizija: 3, radnikProfilId: profileId,
  pokrivenaMesta: 2, cenaRsd: 1200, predlozeniPocetak: null, predlozeniKraj: null,
  napomena: '  Samo utovar.  ', clientRequestId: 'r07-receipt-review-1', ...patch });
const receipt = (patch = {}) => ({ responseId, applicationId: responseId, version: 1, needRevision: 3,
  contentHash: 'a'.repeat(64), status: 'SUBMITTED', pricingMode: 'MY_PRICE', coveredSlots: 2,
  snapshotSchema: 'APPLICATION_V1_SELF_DECLARED', authoritative: true, idempotentReplay: false,
  applicationPriceBasis: 'HOURLY', currency: 'RSD', priceRsd: 1200, ...patch });
function legacyReceipt() {
  const value = receipt({ idempotentReplay: true });
  delete value.applicationPriceBasis; delete value.currency; delete value.priceRsd;
  return value;
}
function harness(result, options = {}) {
  const account = { accountId: ownerId, accountRevision: 1 };
  const session = { user: { id: ownerId }, accountRevision: 1 };
  const calls = [];
  const wire = { rpc: async (name, args) => {
    calls.push({ name, args });
    if (options.afterDispatch) await options.afterDispatch(session);
    return typeof result === 'function' ? result(name, args) : { data: structuredClone(result), error: null };
  } };
  const stubs = {
    'src/data/supabaseClient.ts': { supabaseKlijent: () => wire },
    'src/store/sesija.ts': { sesijaSada: () => session },
  };
  const cache = new Map();
  function load(relative) {
    if (stubs[relative]) return stubs[relative];
    if (cache.has(relative)) return cache.get(relative).exports;
    const filename = path.join(ROOT, relative);
    const module = { exports: {} }; cache.set(relative, module);
    const compiled = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
      fileName: filename, reportDiagnostics: true,
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
    });
    assert.deepEqual((compiled.diagnostics ?? []).filter(item => item.category === ts.DiagnosticCategory.Error), []);
    const localRequire = specifier => {
      if (!specifier.startsWith('.')) return require(specifier);
      const base = path.resolve(path.dirname(filename), specifier);
      const resolved = ['', '.ts', '.tsx', '.js', '/index.ts'].map(suffix => base + suffix)
        .find(candidate => fs.existsSync(candidate) && fs.statSync(candidate).isFile());
      assert.ok(resolved, `${relative}: ${specifier}`);
      return load(path.relative(ROOT, resolved).replaceAll(path.sep, '/'));
    };
    new Function('require', 'module', 'exports', compiled.outputText)(localRequire, module, module.exports);
    return module.exports;
  }
  return { ...load('src/data/applicationSelectionClientService.ts'), ru4: () => load('src/data/ru4Production.ts').ru4Production, account, session, calls };
}

test('fresh hourly receipt confirms exactly 1200 RSD for the reviewed two-person offer', async () => {
  const h = harness(receipt());
  const result = await h.applicationSelectionClientService.podnesiPrijavu(command());
  assert.equal(result.ok, true);
  assert.deepEqual(result.podatak, { prijavaId: responseId, verzija: 1, hash: 'a'.repeat(64), osnovaCene: 'HOURLY' });
  assert.equal(h.calls[0].name, 'rpc_submit_response_with_scope_v2');
  assert.equal(h.calls[0].args.p_price_rsd, 1200);
  assert.equal(h.calls[0].args.p_covered_slots, 2);
  assert.equal(h.calls[0].args.p_provider_capacity, null);
  assert.equal(h.calls[0].args.p_expected_capacity_revision, null);
  assert.equal(h.calls[0].args.p_execution_scope, null);
});

test('single-mode capacity and mixed scope use the same writer with the exact optional intent', async () => {
  for (const scope of [undefined, 'ON_SITE', 'REMOTE']) {
    const k = command({ providerCapacity: 'PRIVATE', providerCapacityRevision: 2,
      ...(scope === undefined ? {} : { executionScope: scope }) });
    const wire = receipt({ providerCapacity: { capacity: 'PRIVATE', revision: 2, categoryId: ID(9) },
      ...(scope === undefined ? {} : { executionScope: scope }) });
    const h = harness(wire);
    assert.equal((await h.applicationSelectionClientService.podnesiPrijavu(k)).ok, true);
    assert.equal(h.calls[0].name, 'rpc_submit_response_with_scope_v2');
    assert.equal(h.calls[0].args.p_provider_capacity, 'PRIVATE');
    assert.equal(h.calls[0].args.p_expected_capacity_revision, 2);
    assert.equal(h.calls[0].args.p_execution_scope, scope ?? null);
  }
});

test('fresh receipt cannot confirm another amount, a missing amount or another currency', async () => {
  for (const patch of [{ priceRsd: 9999 }, { priceRsd: undefined }, { priceRsd: '1200' },
    { currency: 'EUR' }, { currency: undefined }, { currency: null }]) {
    const h = harness(receipt(patch));
    const result = await h.applicationSelectionClientService.podnesiPrijavu(command());
    assert.equal(result.ok, false, JSON.stringify(patch));
    assert.equal(result.kod, 'APPLICATION_SELECTION_INVALID_RECEIPT');
  }
});

test('fresh receipt requires a known explicit application unit', async () => {
  for (const applicationPriceBasis of [undefined, null, 'PER_PERSON', 'HOURLY_TEAM']) {
    const h = harness(receipt({ applicationPriceBasis }));
    const result = await h.applicationSelectionClientService.podnesiPrijavu(command());
    assert.equal(result.ok, false);
    assert.equal(result.kod, 'APPLICATION_SELECTION_INVALID_RECEIPT');
  }
});

test('OFFERS confirms a reviewed total and cannot silently become an hourly offer', async () => {
  const valid = harness(receipt({ pricingMode: 'OFFERS', applicationPriceBasis: 'TOTAL' }));
  assert.equal((await valid.applicationSelectionClientService.podnesiPrijavu(command())).ok, true);
  const invalid = harness(receipt({ pricingMode: 'OFFERS', applicationPriceBasis: 'HOURLY' }));
  assert.equal((await invalid.applicationSelectionClientService.podnesiPrijavu(command())).ok, false);
});

test('a known idempotent replay must still match the original command amount', async () => {
  const good = harness(receipt({ idempotentReplay: true }));
  assert.equal((await good.applicationSelectionClientService.podnesiPrijavu(command())).ok, true);
  const bad = harness(receipt({ idempotentReplay: true, priceRsd: 9999 }));
  assert.equal((await bad.applicationSelectionClientService.podnesiPrijavu(command())).ok, false);
});

test('legacy submit replay is review-required, never a confirmed TOTAL or a conclusive refusal', async () => {
  const h = harness(legacyReceipt());
  const result = await h.applicationSelectionClientService.podnesiPrijavu(command());
  assert.equal(result.ok, false);
  assert.equal(result.kod, 'APPLICATION_PRICE_BASIS_REVIEW_REQUIRED');
  assert.equal(h.conclusiveApplicationRefusal(result), false);
});

test('old metadata shape without replay evidence cannot be accepted as legacy history', async () => {
  const h = harness({ ...legacyReceipt(), idempotentReplay: false });
  const result = await h.applicationSelectionClientService.podnesiPrijavu(command());
  assert.equal(result.ok, false);
  assert.equal(result.kod, 'APPLICATION_SELECTION_INVALID_RECEIPT');
});

test('read-only recovery returns a known exact receipt without submitting again', async () => {
  const h = harness({ found: true, authoritative: true, result: receipt({ idempotentReplay: true }) });
  const result = await h.readApplicationSubmitResult(command(), h.account);
  assert.equal(result.ok, true);
  assert.equal(result.podatak.state, 'CONFIRMED');
  assert.equal(result.podatak.receipt.osnovaCene, 'HOURLY');
  assert.deepEqual(h.calls.map(call => call.name), ['rpc_read_response_submit_result_with_scope_v2']);
  assert.deepEqual(h.calls[0].args, { p_need_id: needId, p_need_revision: 3, p_worker_profile_id: profileId,
    p_covered_slots: 2, p_price_rsd: 1200, p_proposed_start_at: null, p_proposed_end_at: null,
    p_scope_note: '  Samo utovar.  ', p_client_request_id: 'r07-receipt-review-1',
    p_provider_capacity: null, p_expected_capacity_revision: null, p_execution_scope: null });
});

test('read-only legacy recovery proves existence without inventing price metadata', async () => {
  const h = harness({ found: true, authoritative: true, result: legacyReceipt() });
  const result = await h.readApplicationSubmitResult(command(), h.account);
  assert.equal(result.ok, true);
  assert.deepEqual(result.podatak, { state: 'LEGACY_REVIEW_REQUIRED',
    receipt: { prijavaId: responseId, verzija: 1, hash: 'a'.repeat(64) } });
  assert.equal(Object.hasOwn(result.podatak.receipt, 'osnovaCene'), false);
});

test('a not-found read is only NOT_FOUND and provides no receipt or write', async () => {
  const h = harness({ found: false, authoritative: true });
  const result = await h.readApplicationSubmitResult(command(), h.account);
  assert.deepEqual(result, { ok: true, podatak: { state: 'NOT_FOUND' } });
  assert.deepEqual(h.calls.map(call => call.name), ['rpc_read_response_submit_result_with_scope_v2']);
});

test('recovery rejects malformed, nonauthoritative or contradictory envelopes', async () => {
  for (const wire of [null, { found: true, authoritative: false, result: legacyReceipt() },
    { found: 'true', authoritative: true, result: legacyReceipt() },
    { found: false, authoritative: true, result: legacyReceipt() },
    { found: true, authoritative: true, result: receipt() }]) {
    const h = harness(wire);
    const result = await h.readApplicationSubmitResult(command(), h.account);
    assert.equal(result.ok, false);
    assert.equal(result.kod, 'APPLICATION_SUBMIT_RESULT_INVALID');
  }
});

test('recovery rejects a different amount, people, revision or mismatching identity', async () => {
  for (const patch of [{ priceRsd: 9999 }, { coveredSlots: 1 }, { needRevision: 2 },
    { applicationId: ID(8) }, { contentHash: 'bad' }]) {
    const h = harness({ found: true, authoritative: true, result: receipt({ idempotentReplay: true, ...patch }) });
    const result = await h.readApplicationSubmitResult(command(), h.account);
    assert.equal(result.ok, false);
    assert.equal(result.kod, 'APPLICATION_SUBMIT_RESULT_INVALID');
  }
});

test('partial monetary metadata is corruption, not a legacy escape hatch', async () => {
  for (const patch of [{ applicationPriceBasis: null }, { applicationPriceBasis: 'TOTAL' },
    { currency: 'RSD' }, { priceRsd: 1200 }, { currency: 'EUR' }]) {
    const h = harness({ found: true, authoritative: true, result: { ...legacyReceipt(), ...patch } });
    const result = await h.readApplicationSubmitResult(command(), h.account);
    assert.equal(result.ok, false);
    assert.equal(result.kod, 'APPLICATION_SUBMIT_RESULT_INVALID');
  }
});

test('a changed account cannot use the previous account recovery request', async () => {
  const h = harness({ found: true, authoritative: true, result: legacyReceipt() });
  h.session.user = { id: ID(9) }; h.session.accountRevision = 2;
  const result = await h.readApplicationSubmitResult(command(), h.account);
  assert.equal(result.ok, false);
  assert.equal(result.kod, 'AUTH_ACCOUNT_CHANGED');
  assert.equal(h.calls.length, 0);
});

test('late recovery response after account change cannot retire the old owner journal', async () => {
  const h = harness({ found: true, authoritative: true, result: legacyReceipt() }, {
    afterDispatch: session => { session.user = { id: ID(9) }; session.accountRevision = 2; },
  });
  const result = await h.readApplicationSubmitResult(command(), h.account);
  assert.equal(result.ok, false);
  assert.equal(result.kod, 'AUTH_ACCOUNT_CHANGED');
  assert.equal(h.calls.length, 1);
});

test('different key or payload is not replaced by the adapter during recovery', async () => {
  const h = harness(() => ({ data: null, error: { code: '22023', message: 'IDEMPOTENCY_KEY_REUSED' } }));
  const changed = command({ clientRequestId: 'different-request-key', cenaRsd: 1300 });
  const result = await h.readApplicationSubmitResult(changed, h.account);
  assert.equal(result.ok, false);
  assert.equal(h.calls[0].args.p_client_request_id, 'different-request-key');
  assert.equal(h.calls[0].args.p_price_rsd, 1300);
  assert.equal(h.calls.some(call => call.name.startsWith('rpc_submit_response')), false);
});

// RU4 uses the same real receipt and session fence as initial submission.
// SQL result shape comes from the existing 12/13-argument stale writers.
const staleCommand = (patch = {}) => ({prijavaId: responseId, potrebaId: needId,
  ocekivanaVerzija: 1, ocekivanaPotrebaRevizija: 3, akcija: 'KEEP',
  clientRequestId: 'r07-stale-review-1', ...patch});
const staleReceipt = (patch = {}) => ({responseId, needId, needRevision: 3, version: 2,
  action: 'KEEP', status: 'SUBMITTED', authoritative: true, idempotentReplay: false,
  applicationPriceBasis: 'TOTAL', currency: 'RSD', priceRsd: 1200, coveredSlots: 2, ...patch});

test('stale KEEP accepts the exact legacy single-mode receipt and immutable replay', async () => {
  for (const replay of [false,true]) {
    const h = harness(staleReceipt({idempotentReplay:replay}));
    assert.deepEqual(await h.ru4().resolveChangedApplication(staleCommand()),
      {ok:true,podatak:{status:'SUBMITTED',version:2,priceBasis:'TOTAL'}});
    assert.equal(h.calls.length,1);
    assert.equal(h.calls[0].name,'rpc_resolve_stale_response_after_need_edit');
    assert.equal(h.calls[0].args.p_client_request_id,'r07-stale-review-1');
    assert.equal(Object.hasOwn(h.calls[0].args,'p_execution_scope'),false);
  }
});

test('stale command refuses a foreign, incomplete, or inconsistent ACK instead of marking it confirmed', async () => {
  for (const patch of [{responseId:ID(9)},{needId:ID(9)},{needRevision:4},{version:1},{version:3},
    {action:'UPDATE'},{authoritative:false},{idempotentReplay:undefined},{currency:'EUR'},
    {applicationPriceBasis:undefined},{executionScope:'ON_SITE'},{status:'WITHDRAWN'}]) {
    const h = harness(staleReceipt(patch));
    const result=await h.ru4().resolveChangedApplication(staleCommand());
    assert.equal(result.kod,'STALE_RESPONSE_RESOLUTION_UNCONFIRMED',JSON.stringify(patch));
    assert.equal(h.calls.length,1);
  }
});

test('scoped UPDATE checks the exact mode, price, slots and capacity', async () => {
  const input=staleCommand({akcija:'UPDATE',cenaRsd:1500,pokrivenaMesta:2,executionScope:'REMOTE',
    capacityReview:{categoryId:ID(7),revision:4}});
  const value=staleReceipt({action:'UPDATE',priceRsd:1500,executionScope:'REMOTE',
    providerCapacity:{categoryId:ID(7),revision:4,capacity:'PRIVATE'}});
  const enabled=harness(value);
  assert.equal((await enabled.ru4().resolveChangedApplication(input)).podatak.executionScope,'REMOTE');
  assert.equal(enabled.calls[0].name,'rpc_resolve_stale_response_with_scope_v2');
  assert.equal(enabled.calls[0].args.p_execution_scope,'REMOTE');
  for (const patch of [{executionScope:'ON_SITE'},{priceRsd:1499},{coveredSlots:1},
    {providerCapacity:{...value.providerCapacity,revision:5}}]) {
    const h=harness({...value,...patch});
    assert.equal((await h.ru4().resolveChangedApplication(input)).kod,'STALE_RESPONSE_RESOLUTION_UNCONFIRMED');
  }
});

test('WITHDRAW preserves version, needs no scope or capacity, and never repeats a command on lost ACK', async () => {
  const input=staleCommand({akcija:'WITHDRAW'});
  const value={responseId,needId,needRevision:3,version:1,action:'WITHDRAW',status:'WITHDRAWN',authoritative:true,idempotentReplay:false};
  const h=harness(value);
  assert.deepEqual(await h.ru4().resolveChangedApplication(input),{ok:true,podatak:{status:'WITHDRAWN',version:1}});
  const lost=harness(()=>{throw Error('network lost after dispatch');});
  assert.equal((await lost.ru4().resolveChangedApplication(input)).kod,'STALE_RESPONSE_RESOLUTION_FAILED');
  assert.equal(lost.calls.length,1);
  const changed=harness(value,{afterDispatch:session=>{session.accountRevision++;}});
  assert.equal((await changed.ru4().resolveChangedApplication(input)).kod,'AUTH_ACCOUNT_CHANGED');
  const signedOut=harness(value);signedOut.session.user=null;
  assert.equal((await signedOut.ru4().resolveChangedApplication(input)).kod,'AUTH_REQUIRED');
  assert.equal(signedOut.calls.length,0);
});

test('stale rejection retains canonical scope and capacity reasons, not backend prose', async () => {
  for (const code of ['APPLICATION_EXECUTION_SCOPE_REQUIRED','PROVIDER_CAPACITY_STALE','RESPONSE_NOT_OWNED']) {
    const h=harness(()=>({data:null,error:{message:code}}));
    assert.equal((await h.ru4().resolveChangedApplication(staleCommand())).kod,code);
  }
  const h=harness(()=>({data:null,error:{message:'secret backend detail'}}));
  const result=await h.ru4().resolveChangedApplication(staleCommand());
  assert.equal(result.kod,'STALE_RESPONSE_RESOLUTION_FAILED');
  assert.doesNotMatch(result.poruka,/secret/);
});

const closeReceipt = (patch={}) => ({needId,revision:3,requiredSlots:4,closedRemainingSlots:2,
  remainingSearchClosed:true,closedAt:'2026-12-08T12:00:00.123456Z',idempotentReplay:false,authoritative:true,...patch});
test('remaining search close uses one owned RPC and verifies capacity, exact task and actual timestamp', async () => {
  const h=harness(closeReceipt());
  assert.equal((await h.ru4().closeRemainingSearch(needId,3,'close-key-1')).podatak.closedRemainingSlots,2);
  assert.equal(h.calls.length,1);
  assert.equal(h.calls[0].name,'rpc_close_remaining_search');
  for (const patch of [{needId:ID(9)},{revision:4},{closedRemainingSlots:5},{closedRemainingSlots:0},
    {closedAt:'2026-02-30T12:00:00Z'},{authoritative:false},{closedRemainingSlots:undefined}]) {
    const bad=harness(closeReceipt(patch));
    assert.equal((await bad.ru4().closeRemainingSearch(needId,3,'close-key-1')).kod,'REMAINING_SEARCH_CLOSE_INVALID_RESPONSE');
  }
  const replay=harness(closeReceipt({closedRemainingSlots:undefined,idempotentReplay:true}));
  assert.equal((await replay.ru4().closeRemainingSearch(needId,3,'close-key-1')).podatak.closedRemainingSlots,null);
  const changed=harness(closeReceipt(),{afterDispatch:session=>{session.accountRevision++;}});
  assert.equal((await changed.ru4().closeRemainingSearch(needId,3,'close-key-1')).kod,'AUTH_ACCOUNT_CHANGED');
});
