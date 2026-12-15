'use strict';
// Execute the actual Agreement service and receipt/decoder dependencies. Only
// Supabase transport, the current account and unrelated rating reads are mocked.
// This proves the client boundary, not real Auth/PostgREST or native rendering.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const ts = require('typescript');
const ROOT = path.resolve(__dirname, '..');
const SERVICE = 'src/data/agreementClientService.ts';
const ID = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const requester = ID(1), worker = ID(2), agreementId = ID(3), proposalId = ID(4);
const clone = value => structuredClone(value);

function workspace(terms = {}, options = {}) {
  const accountId = options.accountId ?? requester;
  const snapshot = {
    price_rsd: 1200, priceBasis: 'HOURLY', currency: 'RSD',
    covered_slots: 2, required_slots: 5, scope_note: 'Utovar i istovar nameštaja.',
    proposed_start_at: null, proposed_end_at: null,
    ...terms,
  };
  return {
    id: agreementId, needId: ID(5), applicationId: ID(6), currentVersion: 3,
    requesterAccountId: requester, workerAccountId: worker,
    requesterName: 'Milan', workerName: 'Petar', title: 'Pomoć pri selidbi',
    // A later parent change must not redefine the accepted people or price.
    requiredSlots: options.parentPeople ?? 1, priceBasis: 'TOTAL', priceRsd: 9900,
    executionMode: snapshot.executionScope === 'REMOTE' ? 'REMOTE' : 'PHYSICAL', status: 'CONFIRMED', agreementStatus: 'CONFIRMED',
    createdAt: '2026-11-07T09:00:00Z', terms: snapshot,
    actionState: {
      agreementId, agreementVersion: 3, accountId, authoritative: true,
      canProposeChange: true, canRespondChange: true, canWithdrawChange: true,
      canMarkWorkDone: true, canConfirmCompletion: true, canCancel: true,
      pendingChanges: options.proposedTerms ? [{
        id: proposalId, baseVersion: 3, proposedByAccountId: worker,
        createdAt: '2026-11-07T09:10:00Z', reason: 'Dogovorena dopuna.',
        proposedTerms: { ...snapshot, price_rsd: 1400, ...options.proposedTerms },
      }] : [],
    },
  };
}

function harness(raw, accountId = requester, controls = {}) {
  const account = { accountId, accountRevision: 1 };
  const session = { user: { id: accountId }, accountRevision: 1 };
  const calls = [];
  const transport = {
    auth: { getUser: controls.auth ?? (async () => ({ data: { user: session.user }, error: null })) },
    rpc(name, args) {
      calls.push({ name, args });
      if (name === 'rpc_get_agreement_workspace') {
        const call = calls.at(-1), response = controls.reply ? controls.reply() : Promise.resolve({ data: clone(raw), error: null });
        return Object.assign(response, { abortSignal(signal) { call.signal = signal; return response; } });
      }
      if (name === 'rpc_list_my_agreements_page') return Promise.resolve({ data: { items: [clone(raw)], hasMore: false }, error: null });
      if (name === 'rpc_respond_agreement_change') return Promise.resolve({ data: {
        proposalId, accepted: args.p_accept, agreementVersion: 3 + (args.p_accept ? 1 : 0), authoritative: true,
      }, error: null });
      if (name === 'rpc_propose_agreement_change_v2') return Promise.resolve({ data: proposalId, error: null });
      if (name === 'rpc_cancel_agreement') return Promise.resolve({ data: null, error: null });
      throw new Error(`Unexpected RPC: ${name}`);
    },
  };
  const overrides = {
    'src/data/supabaseClient.ts': { supabaseKlijent: () => transport },
    'src/store/sesija.ts': { sesijaSada: () => session },
  };
  const cache = new Map();
  function load(relative) {
    if (overrides[relative]) return overrides[relative];
    if (cache.has(relative)) return cache.get(relative).exports;
    const filename = path.join(ROOT, relative);
    const source = process.env.USKOCI_R07_AGREEMENT_PREIMAGE && relative === SERVICE
      ? execFileSync('git', ['show', `${process.env.USKOCI_R07_AGREEMENT_PREIMAGE}:${relative}`], { cwd: ROOT, encoding: 'utf8' })
      : fs.readFileSync(filename, 'utf8');
    const compiled = ts.transpileModule(source, { fileName: filename,
      compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS }, reportDiagnostics: true });
    const syntaxErrors = (compiled.diagnostics ?? []).filter(item => item.category === ts.DiagnosticCategory.Error);
    assert.deepEqual(syntaxErrors, [], `Syntax diagnostics in ${relative}`);
    const module = { exports: {} }; cache.set(relative, module);
    const localRequire = specifier => {
      if (!specifier.startsWith('.')) return require(specifier);
      const base = path.resolve(path.dirname(filename), specifier);
      const resolved = ['', '.ts', '.tsx', '.js', '/index.ts'].map(suffix => base + suffix)
        .find(candidate => fs.existsSync(candidate) && fs.statSync(candidate).isFile());
      assert.ok(resolved, `Unresolved local import ${specifier} in ${relative}`);
      return load(path.relative(ROOT, resolved).replaceAll(path.sep, '/'));
    };
    new Function('require', 'module', 'exports', compiled.outputText)(localRequire, module, module.exports);
    return module.exports;
  }
  return { ...load(SERVICE), account, calls, session, load };
}

test('accepted hourly amount, people and original task count survive a later parent edit', async () => {
  const h = harness(workspace());
  const row = await h.agreementClientService.dogovor(agreementId);
  assert.equal(row.cena.iznos, 1200);
  assert.equal(row.cena.valuta, 'RSD');
  assert.equal(row.osnovaCene, 'HOURLY');
  assert.deepEqual(row.pokrivenost, { ukupno: 5, popunjeno: 2, preostalo: 3, udeo: 0.4 });
  assert.equal(row.ucesnici.find(person => person.uloga === 'uskocer').mesta, 2);
  assert.equal(row.prihvacenObim, 'Utovar i istovar nameštaja.');
});

test('both participants and the paged list read the same frozen terms', async () => {
  for (const accountId of [requester, worker]) {
    const h = harness(workspace({}, { accountId, parentPeople: 10 }), accountId);
    const detail = await h.agreementClientService.dogovor(agreementId);
    const [listed] = await h.agreementClientService.mojiDogovori({ includeRatings: false });
    for (const row of [detail, listed]) {
      assert.equal(row.cena.iznos, 1200);
      assert.equal(row.osnovaCene, 'HOURLY');
      assert.equal(row.pokrivenost.popunjeno, 2);
      assert.equal(row.pokrivenost.ukupno, 5);
      assert.equal(row.ucesnici.find(person => person.uloga === 'uskocer').mesta, 2);
    }
  }
});

test('completed Agreement rating state comes from the list page, and omission is an invalid projection', async () => {
  const completed = { ...workspace(), status: 'COMPLETED', agreementStatus: 'COMPLETED', ratingDue: true };
  const admitted = harness(completed);
  const [listed] = await admitted.agreementClientService.mojiDogovori();
  assert.equal(listed.stanjeProvereOcene, 'DUE');
  assert.equal(admitted.calls.filter(call => call.name === 'rpc_get_my_agreement_review_v2').length, 0);
  const malformed = harness({ ...completed, ratingDue: undefined });
  await assert.rejects(malformed.agreementClientService.mojiDogovori(), /AGREEMENT_LIST_INVALID_PROJECTION/);
  assert.equal(malformed.calls.filter(call => call.name === 'rpc_get_my_agreement_review_v2').length, 0);
});

test('TOTAL is the accepted application amount, even for a partially covered task', async () => {
  const h = harness(workspace({ price_rsd: 4800, priceBasis: 'TOTAL' }));
  const row = await h.agreementClientService.dogovor(agreementId);
  assert.equal(row.cena.iznos, 4800);
  assert.equal(row.osnovaCene, 'TOTAL');
  assert.equal(row.pokrivenost.popunjeno, 2);
});

test('legacy missing original task count remains unknown without shrinking accepted people', async () => {
  const raw = workspace(); delete raw.terms.required_slots;
  const h = harness(raw);
  const row = await h.agreementClientService.dogovor(agreementId);
  assert.deepEqual(row.pokrivenost, { ukupno: 0, popunjeno: 2, preostalo: 0, udeo: 0 });
  assert.equal(row.ucesnici.find(person => person.uloga === 'uskocer').mesta, 2);
});

test('legacy missing basis remains UNKNOWN, while the saved price_rsd retains its RSD meaning', async () => {
  const raw = workspace(); delete raw.terms.priceBasis; delete raw.terms.currency;
  const h = harness(raw);
  const row = await h.agreementClientService.dogovor(agreementId);
  assert.equal(row.osnovaCene, null);
  assert.equal(row.cena.iznos, 1200);
  assert.equal(row.cena.valuta, 'RSD');
  assert.match(row.cena.prikaz, /RSD/);
});

test('explicit null basis is UNKNOWN, never inferred from current parent pricing', async () => {
  const row = await harness(workspace({ priceBasis: null })).agreementClientService.dogovor(agreementId);
  assert.equal(row.osnovaCene, null);
  assert.equal(row.cena.iznos, 1200);
});

test('explicit unsupported accepted price units and currencies are refused', async () => {
  for (const priceBasis of ['PER_PERSON', 'HOURLY_TEAM', '', 1]) {
    const h = harness(workspace({ priceBasis }));
    await assert.rejects(h.agreementClientService.dogovor(agreementId), /AGREEMENT_PRICE_BASIS_INVALID/);
  }
  for (const currency of ['EUR', 'rsd', '', 1]) {
    const h = harness(workspace({ currency }));
    await assert.rejects(h.agreementClientService.dogovor(agreementId), /AGREEMENT_CURRENCY_INVALID/);
  }
});

test('malformed accepted people cannot become one person or a clamped parent count', async () => {
  for (const covered_slots of [undefined, null, 0, -1, 51, 1.5, '2']) {
    const h = harness(workspace({ covered_slots }));
    await assert.rejects(h.agreementClientService.dogovor(agreementId), /AGREEMENT_COVERAGE_INVALID/);
  }
  for (const required_slots of [0, 1, 51, 2.5, '5']) {
    const h = harness(workspace({ required_slots }));
    await assert.rejects(h.agreementClientService.dogovor(agreementId), /AGREEMENT_COVERAGE_INVALID/);
  }
});

test('known hourly price change retains the same unit and accepted number of people', async () => {
  const h = harness(workspace({}, { proposedTerms: {} }));
  const result = await h.agreementChangeService.read(agreementId, h.account);
  assert.equal(result.ok, true);
  const state = result.podatak;
  assert.equal(state.terms.priceBasis, 'HOURLY');
  assert.equal(state.terms.coveredSlots, 2);
  assert.equal(state.proposals[0].terms.priceRsd, 1400);
  assert.equal(state.proposals[0].terms.priceBasis, 'HOURLY');
  assert.equal(state.proposals[0].terms.coveredSlots, 2);
  const detail = await h.agreementClientService.dogovor(agreementId);
  assert.match(detail.radnje.predlogIzmene.izmene[0].sada, /\/sat po osobi/);
  assert.match(detail.radnje.predlogIzmene.izmene[0].predlog, /\/sat po osobi/);
  const response = await h.agreementChangeService.respond(state.proposals[0], true, h.account);
  assert.equal(response.ok, true);
  assert.equal(response.podatak.agreementVersion, 4);
});

test('a price proposal changes only the requested fields of the reviewed version', async () => {
  const h = harness(workspace({ executionScope: 'REMOTE' }));
  const command = { dogovorId: agreementId, ocekivanaVerzija: 3, clientRequestId: ID(17),
    izmena: { cenaIznos: 1600, cenaValuta: 'RSD' } };
  const result = await h.agreementChangeService.propose(command, h.account);
  assert.deepEqual(result.podatak, { proposalId });
  assert.deepEqual(h.calls, [{ name: 'rpc_propose_agreement_change_v2', args: {
    p_agreement_id: agreementId, p_expected_version: 3, p_client_request_id: ID(17), p_reason: null,
    p_patch: { price_rsd: 1600, currency: 'RSD' },
  } }]);
  const current = await h.agreementChangeService.read(agreementId, h.account);
  assert.equal(current.podatak.terms.priceRsd, 1200);
  assert.equal(current.podatak.terms.executionScope, 'REMOTE');
  assert.equal(current.podatak.terms.coveredSlots, 2);
  assert.equal(current.podatak.terms.priceBasis, 'HOURLY');
});

test('proposals cannot change the accepted unit, mode or people under a price-only change', async () => {
  for (const proposedTerms of [{ priceBasis: 'TOTAL' }, { covered_slots: 1 }, { executionScope: 'REMOTE' }]) {
    const h = harness(workspace({ executionScope: 'ON_SITE' }, { proposedTerms }));
    const result = await h.agreementChangeService.read(agreementId, h.account);
    assert.equal(result.ok, false);
    assert.equal(result.kod, 'AGREEMENT_CHANGE_INVALID_RECEIPT');
    const detail = await h.agreementClientService.dogovor(agreementId);
    assert.equal(detail.radnje.predlogIzmene, null);
    assert.equal(h.calls.some(call => call.name === 'rpc_respond_agreement_change'), false);
  }
});

test('unknown accepted basis prevents proposing or accepting a reinterpretation', async () => {
  const h = harness(workspace({ priceBasis: null }, { proposedTerms: { priceBasis: 'TOTAL' } }));
  const result = await h.agreementChangeService.read(agreementId, h.account);
  assert.equal(result.ok, true);
  assert.equal(result.podatak.terms, null);
  assert.equal(result.podatak.actions.canProposeChange, false);
  assert.equal(result.podatak.proposals[0].termsAvailable, false);
  const response = await h.agreementChangeService.respond(result.podatak.proposals[0], true, h.account);
  assert.equal(response.ok, false);
  assert.equal(response.kod, 'CHANGE_TERMS_INVALID');
  assert.equal(h.calls.some(call => call.name === 'rpc_respond_agreement_change'), false);
});

test('unknown proposal terms may be rejected without accepting guessed price terms', async () => {
  const h = harness(workspace({}, { proposedTerms: { priceBasis: null } }));
  const result = await h.agreementChangeService.read(agreementId, h.account);
  assert.equal(result.ok, true);
  const proposal = result.podatak.proposals[0];
  assert.equal(proposal.termsAvailable, false);
  const accept = await h.agreementChangeService.respond(proposal, true, h.account);
  assert.equal(accept.ok, false);
  const reject = await h.agreementChangeService.respond(proposal, false, h.account);
  assert.equal(reject.ok, true);
  assert.equal(reject.podatak.accepted, false);
  assert.deepEqual(h.calls.filter(call => call.name === 'rpc_respond_agreement_change').map(call => call.args.p_accept), [false]);
});

test('unsupported proposal currency remains unavailable and never converts to RSD', async () => {
  const h = harness(workspace({}, { proposedTerms: { currency: 'EUR' } }));
  const result = await h.agreementChangeService.read(agreementId, h.account);
  assert.equal(result.ok, true);
  assert.equal(result.podatak.proposals[0].termsAvailable, false);
  assert.equal(result.podatak.proposals[0].terms, null);
});

test('legacy omission of redundant currency preserves the explicit RSD price and known basis', async () => {
  const raw = workspace({}, { proposedTerms: {} });
  delete raw.terms.currency; delete raw.actionState.pendingChanges[0].proposedTerms.currency;
  const h = harness(raw);
  const result = await h.agreementChangeService.read(agreementId, h.account);
  assert.equal(result.ok, true);
  assert.equal(result.podatak.terms.currency, 'RSD');
  assert.equal(result.podatak.proposals[0].terms.currency, 'RSD');
  assert.equal(result.podatak.proposals[0].termsAvailable, true);
});

test('respond refuses a restored malformed proposal before any RPC write', async () => {
  for (const delta of [{ priceBasis: undefined }, { currency: 'EUR' }, { coveredSlots: 0 }, { priceRsd: 0 }]) {
    const h = harness(workspace({}, { proposedTerms: {} }));
    const result = await h.agreementChangeService.read(agreementId, h.account);
    const proposal = result.podatak.proposals[0];
    const response = await h.agreementChangeService.respond({ ...proposal, terms: { ...proposal.terms, ...delta } }, true, h.account);
    assert.equal(response.ok, false);
    assert.equal(response.kod, 'CHANGE_TERMS_INVALID');
    assert.equal(h.calls.some(call => call.name === 'rpc_respond_agreement_change'), false);
  }
});

test('unknown old price basis does not remove authorized cancellation or read-only details', async () => {
  const h = harness(workspace({ priceBasis: null }));
  const result = await h.agreementChangeService.read(agreementId, h.account);
  assert.equal(result.ok, true);
  assert.equal(result.podatak.actions.canCancel, true);
  assert.equal(result.podatak.actions.canProposeChange, false);
  // WI-21: the cancellation carries the terms version the person was shown.
  const cancelled = await h.agreementChangeService.cancel(agreementId, 'Dogovoreno otkazivanje.', result.podatak.agreementVersion, h.account);
  assert.equal(cancelled.ok, true);
  assert.deepEqual(h.calls.find(call => call.name === 'rpc_cancel_agreement').args,
    { p_agreement_id: agreementId, p_reason: 'Dogovoreno otkazivanje.', p_expected_terms_version: result.podatak.agreementVersion });
  const detail = await h.agreementClientService.dogovor(agreementId);
  assert.equal(detail.pokrivenost.popunjeno, 2);
  assert.equal(detail.prihvacenObim, 'Utovar i istovar nameštaja.');
});

test('workspace read is owned by the exact requested agreement and participant account',async()=>{
 for(const raw of [
  {...workspace(),id:ID(999)},
  {...workspace(),requesterAccountId:ID(999)},
  {...workspace(),workerAccountId:requester},
  {...workspace(),workerAccountId:null},
  false
 ]){
  const h=harness(raw);
  await assert.rejects(h.agreementClientService.dogovor(agreementId),/AGREEMENT_READ_INVALID/);
 }
 const h=harness(workspace());
 await assert.rejects(h.agreementClientService.dogovor('invalid'),/AGREEMENT_READ_INVALID/);
 assert.equal(h.calls.length,0);
 const row=await h.agreementClientService.dogovor(agreementId);
 assert.equal(row.id,agreementId);assert.ok(h.calls[0].signal instanceof AbortSignal);
 const absent=harness(null);
 assert.equal(await absent.agreementClientService.dogovor(agreementId),null);
});
test('workspace read cannot dispatch after a changed account during Auth',async()=>{
 let resolve;const auth=new Promise(r=>{resolve=r});
 const h=harness(workspace(),requester,{auth:()=>auth});
 const pending=h.agreementClientService.dogovor(agreementId);
 h.session.accountRevision++;
 resolve({data:{user:{id:requester}},error:null});
 await assert.rejects(pending,/AUTH_ACCOUNT_CHANGED/);
 assert.equal(h.calls.length,0);
});
test('workspace read discards late same-account response from a previous session generation',async()=>{
 let resolve,started;const reply=new Promise(r=>{resolve=r}),dispatch=new Promise(r=>{started=r});
 const h=harness(workspace(),requester,{reply:()=>{started();return reply;}});
 const pending=h.agreementClientService.dogovor(agreementId);
 await dispatch;h.session.accountRevision++;
 resolve({data:workspace(),error:null});
 await assert.rejects(pending,/AUTH_ACCOUNT_CHANGED/);
 assert.equal(h.calls.length,1);
});


test('retained Agreement list refuses a foreign or self-paired document instead of showing it as my work', async () => {
  for (const patch of [{requesterAccountId:ID(8),workerAccountId:ID(9)},
    {workerAccountId:requester},{workerAccountId:null},{id:'not-an-agreement'}]) {
    const h=harness({...workspace(),...patch});
    await assert.rejects(h.agreementClientService.mojiDogovori({includeRatings:false}),/AGREEMENT_LIST_INVALID_PROJECTION/);
    assert.equal(h.calls.length,1);
    assert.equal(h.calls[0].name,'rpc_list_my_agreements_page');
  }
});
test('accepted REMOTE and ON_SITE mode agree on both workspace and retained list; REMOTE never projects place', async () => {
  for (const accountId of [requester,worker]) for (const executionScope of ['REMOTE','ON_SITE']) {
    const remote=executionScope==='REMOTE';
    const raw={...workspace({executionScope},{accountId}),executionMode:remote?'REMOTE':'PHYSICAL',
      approximateArea:'Liman',approximateCity:'Novi Sad'};
    const h=harness(raw,accountId);
    const detail=await h.agreementClientService.dogovor(agreementId);
    const [listed]=await h.agreementClientService.mojiDogovori({includeRatings:false});
    for (const row of [detail,listed]) {
      assert.equal(row.nacinIzvrsenja,executionScope);
      assert.equal(row.rezim,remote?'DALJINSKI':'FIZICKI');
      assert.equal(row.kontakt.lokacijaPostoji,!remote);
      assert.equal(row.kontakt.tacnaLokacija,null);
      assert.equal(row.putanjaTekst,remote?'':'Liman, Novi Sad');
      assert.equal(row.ucesnici.find(p=>p.viSte).id,accountId);
    }
    const bad=harness({...raw,executionMode:remote?'PHYSICAL':'REMOTE'},accountId);
    await assert.rejects(bad.agreementClientService.dogovor(agreementId),/AGREEMENT_EXECUTION_SCOPE_INVALID/);
    await assert.rejects(bad.agreementClientService.mojiDogovori({includeRatings:false}),/AGREEMENT_EXECUTION_SCOPE_INVALID/);
  }
});


test('an accepted reply is read with its terms, a stale version only allows readback', async () => {
  const raw = workspace({ executionScope: 'ON_SITE' }, { proposedTerms: {} });
  raw.actionState.canProposeChange = false;
  const h = harness(raw);
  const { AgreementActionsController } = h.load('src/ui/agreements/AgreementActionsController.ts');
  const { deferred } = require('./ux-component-harness.cjs');
  const held = deferred();
  let reads = 0, receipts = 0;
  const controller = new AgreementActionsController({ agreementId, account: h.account, current: () => true,
    storage: { getItem: async () => null, setItem: async () => {}, removeItem: async () => {} },
    service: { ...h.agreementChangeService,
      read: async (...args) => {
        if (++reads === 2) await held.promise;
        return h.agreementChangeService.read(...args);
      },
      readCommand: async (id, key) => {
        receipts++;
        assert.equal(id, agreementId);
        assert.deepEqual(key, { proposalId });
        return { ok: true, podatak: { found: true, proposalId, agreementId, status: 'ACCEPTED', proposedBy: worker, baseVersion: 3 } };
      },
    },
  });
  await controller.load();
  const proposal = controller.snapshot().snapshot.proposals[0];
  const pending = controller.submit({ kind: 'RESPOND', proposal, accept: true });
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(receipts, 1, 'the receipt does not wait behind the terms');
  held.resolve();
  await pending;
  assert.equal(controller.snapshot().phase, 'UNKNOWN');
  assert.equal(controller.snapshot().canRetry, false);
  await controller.retry();
  raw.currentVersion = raw.actionState.agreementVersion = 4;
  raw.terms = raw.actionState.pendingChanges[0].proposedTerms;
  raw.actionState.pendingChanges = [];
  await controller.refresh();
  assert.equal(controller.snapshot().phase, 'CONFIRMED');
  assert.equal(controller.snapshot().snapshot.terms.priceRsd, 1400);
  assert.equal(h.calls.filter(call => call.name === 'rpc_respond_agreement_change').length, 1);
});
