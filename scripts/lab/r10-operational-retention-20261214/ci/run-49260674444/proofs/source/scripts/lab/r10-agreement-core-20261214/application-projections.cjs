'use strict';
// Executes the production adapters and the actual composer recovery function
// against original authenticated SQL outputs from this CORE behavior run.
// Only transport, active-session state and device storage are local seams.
// This is client integration evidence; it is not an additional hosted/RLS test.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const ROOT = path.resolve(__dirname, '../../..');
const proofPath = process.env.USKOCI_AGREEMENT_CORE_PROJECTIONS_PROOF;
assert.ok(proofPath, 'USKOCI_AGREEMENT_CORE_PROJECTIONS_PROOF is required; no synthetic positive fallback');
const proof = JSON.parse(fs.readFileSync(proofPath, 'utf8'));
assert.equal(proof.status, 'PASS', 'the original SQL behavior must have completed successfully');
const original = proof.clientProjections?.applications;
assert.ok(original && typeof original === 'object', 'original Application RPC projections are required');
const uuid = value => typeof value === 'string' && /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(value);
assert.ok(uuid(original.accountId));
assert.equal(original.command.worker_account_id, original.accountId);
assert.equal(original.activeCommand.worker_account_id, original.accountId);
assert.equal(original.command.id, original.activeCommand.id);
assert.equal(original.command.need_id, original.activeCommand.need_id);
assert.deepEqual(original.pageRequest, { scope: 'ALL', limit: 30, cursor: null });
for (const value of [original.submitExpiredError, original.readReplayExpiredError]) {
  assert.equal(value.message, 'AGREEMENT_CONTENT_EXPIRED');
  assert.equal(value.code, '55000');
}
const RPC_KEYS = ['p_need_id', 'p_need_revision', 'p_worker_profile_id', 'p_covered_slots', 'p_price_rsd',
  'p_proposed_start_at', 'p_proposed_end_at', 'p_scope_note', 'p_client_request_id',
  'p_provider_capacity', 'p_expected_capacity_revision', 'p_execution_scope'];
assert.deepEqual(Object.keys(original.submitCommand).sort(), [...RPC_KEYS].sort());
assert.equal(original.submitCommand.p_need_id, original.command.need_id);
const foreignId = original.accountId.slice(0, -1) + (original.accountId.endsWith('0') ? '1' : '0');

// This translates the original INPUT arguments to the existing client command.
// No positive response, price, marker, timestamp or error is reconstructed.
function inputCommand() {
  const p = original.submitCommand;
  return Object.freeze({
    potrebaId: p.p_need_id, potrebaRevizija: p.p_need_revision, radnikProfilId: p.p_worker_profile_id,
    pokrivenaMesta: p.p_covered_slots, cenaRsd: p.p_price_rsd,
    predlozeniPocetak: p.p_proposed_start_at, predlozeniKraj: p.p_proposed_end_at,
    napomena: p.p_scope_note, clientRequestId: p.p_client_request_id,
    ...(p.p_provider_capacity === null ? {} : { providerCapacity: p.p_provider_capacity }),
    ...(p.p_expected_capacity_revision === null ? {} : { providerCapacityRevision: p.p_expected_capacity_revision }),
    ...(p.p_execution_scope === null ? {} : { executionScope: p.p_execution_scope }),
  });
}
function commandRecord(command = inputCommand()) {
  return { version: 1, accountId: original.accountId, needId: command.potrebaId, command,
    ...(original.activeCommand.price_basis === null ? {} : { applicationPriceBasis: original.activeCommand.price_basis }) };
}
const subject = {
  prijavaId: original.command.id, potrebaId: original.command.need_id,
  prijavaVerzija: original.command.current_version,
};
function originalData(value) { return { data: structuredClone(value), error: null }; }
function originalError(value) { return { data: null, error: structuredClone(value) }; }

function harness(respond, options = {}) {
  const account = { accountId: original.accountId, accountRevision: 1 };
  const session = { user: { id: account.accountId }, accountRevision: account.accountRevision };
  const calls = [], device = new Map(), storageCalls = [];
  let failedRemovals = options.failRemoveCount ?? 0;
  const current = () => session.user?.id === account.accountId && session.accountRevision === account.accountRevision;
  const storage = {
    async getItem(key) { storageCalls.push({ kind: 'get', key }); return device.get(key) ?? null; },
    async setItem(key, value) { storageCalls.push({ kind: 'set', key }); device.set(key, value); },
    async removeItem(key) {
      storageCalls.push({ kind: 'remove', key });
      if (failedRemovals > 0) { failedRemovals--; throw new Error('DECLARED_DEVICE_STORAGE_FAILURE'); }
      device.delete(key);
    },
  };
  const wire = {
    rpc(name, args) {
      calls.push({ name, args: structuredClone(args) });
      const request = Promise.resolve().then(async () => {
        if (options.afterDispatch) await options.afterDispatch(session);
        return respond(name, args);
      });
      request.abortSignal = () => request;
      return request;
    },
    from() { assert.fail('Retained Application must not open an edit/table-read path'); },
  };
  const stubs = {
    'src/data/supabaseClient.ts': { supabaseKlijent: () => wire },
    'src/store/sesija.ts': { sesijaSada: () => session },
    // Preserve the real ES-module default export across CommonJS interop.
    'src/data/appStorage.ts': { __esModule: true, default: storage },
  };
  const cache = new Map();
  function compile(source, filename) {
    const compiled = ts.transpileModule(source, {
      fileName: filename, reportDiagnostics: true,
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
    });
    assert.deepEqual((compiled.diagnostics ?? []).filter(d => d.category === ts.DiagnosticCategory.Error), []);
    return compiled.outputText;
  }
  function load(relative) {
    if (stubs[relative]) return stubs[relative];
    if (cache.has(relative)) return cache.get(relative).exports;
    const filename = path.join(ROOT, relative), module = { exports: {} };
    cache.set(relative, module);
    const localRequire = specifier => {
      if (!specifier.startsWith('.')) return require(specifier);
      const base = path.resolve(path.dirname(filename), specifier);
      const resolved = ['', '.ts', '.tsx', '.js', '/index.ts'].map(suffix => base + suffix)
        .find(candidate => fs.existsSync(candidate) && fs.statSync(candidate).isFile());
      assert.ok(resolved, relative + ': ' + specifier);
      return load(path.relative(ROOT, resolved).replaceAll(path.sep, '/'));
    };
    new Function('require', 'module', 'exports', compile(fs.readFileSync(filename, 'utf8'), filename))(localRequire, module, module.exports);
    return module.exports;
  }
  const selection = load('src/data/applicationSelectionClientService.ts');
  const journal = load('src/data/applicationCommandJournal.ts').applicationCommandJournal;
  // Select the exact function node from the production route. It runs unchanged;
  // no React mount, copied implementation or alternate recovery model is used.
  const routePath = path.join(ROOT, 'src/app/(app)/prilike/[id]/prijava.tsx');
  const ast = ts.createSourceFile(routePath, fs.readFileSync(routePath, 'utf8'), ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX);
  assert.equal(ast.parseDiagnostics.length, 0);
  const functions = ast.statements.filter(node => ts.isFunctionDeclaration(node) && node.name?.text === 'recoverSavedApplication');
  assert.equal(functions.length, 1, 'exact production recovery function');
  const constants = ast.statements.filter(node => ts.isVariableStatement(node)
    && node.declarationList.declarations.some(d => ts.isIdentifier(d.name) && d.name.text === 'NOT_RETIRED_ON_DEVICE'));
  assert.equal(constants.length, 1);
  const body = constants[0].getText(ast) + '\n' + functions[0].getText(ast);
  const recover = new Function('readApplicationSubmitResult', 'isApplicationContentExpired', 'applicationCommandJournal',
    compile(body, routePath) + '\nreturn recoverSavedApplication;')(
      selection.readApplicationSubmitResult, selection.isApplicationContentExpired, journal);
  return { ...selection, lifecycle: load('src/data/applicationClientService.ts').applicationClientService,
    command: load('src/data/myApplicationsClientService.ts'), journal, recover, account, session, current, calls, device, storageCalls };
}
function projections(page, command) {
  return harness(name => {
    if (name === 'rpc_list_my_applications_page') return originalData(page);
    if (name === 'rpc_read_own_application_command_state_v1') return originalData(command);
    assert.fail('Unexpected RPC: ' + name);
  });
}
function replayHarness(options) {
  return harness(name => {
    if (name === 'rpc_submit_response_with_scope_v2') return originalError(original.submitExpiredError);
    if (name === 'rpc_read_response_submit_result_with_scope_v2') return originalError(original.readReplayExpiredError);
    assert.fail('Unexpected RPC: ' + name);
  }, options);
}

test('original ordinary and minimized Application RPCs pass canonical list/command decoders; malformed and foreign rows fail', async () => {
  const before = projections(original.activePage, original.activeCommand);
  const beforePage = await before.lifecycle.mojePrijaveStrana(original.pageRequest);
  const active = beforePage.items.find(row => row.prijavaId === subject.prijavaId);
  assert.ok(active, 'the original pre-minimization page contains the selected response');
  assert.equal(active.coreRetention, undefined);
  const activeDocument = original.activePage.items.find(row => row.applicationId === subject.prijavaId);
  assert.ok(activeDocument);
  assert.equal(active.cena.iznos, Number(activeDocument.priceRsd));
  assert.ok(active.cena.iznos > 0);
  const beforeCommand = await before.command.readApplicationCommandState(subject);
  assert.equal(beforeCommand.ok, true);
  assert.equal(beforeCommand.podatak.priceRsd, original.activeCommand.price_rsd);
  assert.equal(beforeCommand.podatak.coreRetention, undefined);

  const after = projections(original.page, original.command);
  const afterPage = await after.lifecycle.mojePrijaveStrana(original.pageRequest);
  const retained = afterPage.items.find(row => row.prijavaId === subject.prijavaId);
  assert.ok(retained, 'the exact selected response remains in the original history');
  const retiredDocument = original.page.items.find(row => row.applicationId === subject.prijavaId);
  assert.ok(retiredDocument);
  assert.equal(retained.stanje, 'SELECTED');
  assert.equal(retained.cena, null);
  assert.equal(retained.zadatak, undefined);
  assert.equal(retained.nacinIzvrsenja, undefined);
  assert.equal(retained.napomena, '');
  assert.equal(retained.opis, '');
  assert.equal(retained.mozePovuci, false);
  assert.equal(retained.traziPaznju, false);
  assert.equal(retained.dogovorId, retiredDocument.agreementId);
  assert.deepEqual(retained.coreRetention, retiredDocument.coreRetention);
  assert.equal(retained.pokrivaMesta, retained.coreRetention.coveredSlots);
  const afterCommand = await after.command.readApplicationCommandState(subject);
  assert.equal(afterCommand.ok, true);
  assert.equal(afterCommand.podatak.priceRsd, null);
  assert.equal(afterCommand.podatak.proposedStartAt, null);
  assert.equal(afterCommand.podatak.proposedEndAt, null);
  assert.equal(afterCommand.podatak.scopeNote, '');
  assert.equal(afterCommand.podatak.agreementId, original.command.agreement_id);
  assert.deepEqual(afterCommand.podatak.coreRetention, original.command.coreRetention);
  const callsBeforeEdit = after.calls.length;
  assert.equal((await after.command.readExistingApplicationInterval(retained)).kod, 'AGREEMENT_CONTENT_EXPIRED');
  assert.equal((await after.command.readStaleApplicationCapacity(retained)).kod, 'AGREEMENT_CONTENT_EXPIRED');
  assert.equal(after.calls.length, callsBeforeEdit, 'retained history does not begin an edit/capacity recovery');

  // Negative copies only: changing a proven response never creates positive evidence.
  for (const mutate of [
    row => { row.state = 'SUBMITTED'; },
    row => { row.coreRetention.calendarYears = 2; },
    row => { row.coreRetention.completedAt = '2020-02-30T12:00:00Z'; },
    row => { row.priceRsd = 1; },
    row => { delete row.coreRetention; },
  ]) {
    const corrupt = structuredClone(original.page);
    mutate(corrupt.items.find(row => row.applicationId === subject.prijavaId));
    const rejected = projections(corrupt, original.command);
    await assert.rejects(() => rejected.lifecycle.mojePrijaveStrana(original.pageRequest));
  }
  const ordinaryNull = structuredClone(original.activePage);
  ordinaryNull.items.find(row => row.applicationId === subject.prijavaId).priceRsd = null;
  await assert.rejects(() => projections(ordinaryNull, original.activeCommand).lifecycle.mojePrijaveStrana(original.pageRequest));
  for (const corrupt of [
    { ...original.command, worker_account_id: foreignId },
    { ...original.command, id: foreignId },
    { ...original.command, coreRetention: { ...original.command.coreRetention, coveredSlots: 0 } },
  ]) {
    assert.equal((await projections(original.page, corrupt).command.readApplicationCommandState(subject)).ok, false);
  }
});

test('original expired submit/read replies retire only the exact device journal and never resubmit or fabricate a receipt', async () => {
  const input = inputCommand(), record = commandRecord(input);
  const warm = replayHarness({ failRemoveCount: 1 });
  await warm.journal.save(record, warm.current);
  const expired = await warm.applicationSelectionClientService.podnesiPrijavu(input);
  assert.equal(warm.isApplicationContentExpired(expired), true);
  assert.equal(warm.conclusiveApplicationRefusal(expired), false, 'an old accepted application is not a new refusal');
  assert.equal(expired.ok, false);
  assert.equal(expired.kod, 'AGREEMENT_CONTENT_EXPIRED');
  assert.equal(Object.hasOwn(expired, 'podatak'), false);
  assert.deepEqual(warm.calls, [{ name: 'rpc_submit_response_with_scope_v2', args: original.submitCommand }]);

  const failedLocalRetirement = await warm.recover(record, warm.account, warm.current, expired);
  assert.equal(failedLocalRetirement.ok, false);
  assert.equal(failedLocalRetirement.kod, 'APPLICATION_JOURNAL_RETIRE_FAILED');
  assert.equal((await warm.journal.load(record.accountId, record.needId)).state, 'PRESENT');
  const recovered = await warm.recover(record, warm.account, warm.current, expired);
  assert.deepEqual(recovered, { ok: true, podatak: { state: 'CONTENT_EXPIRED' } });
  assert.equal((await warm.journal.load(record.accountId, record.needId)).state, 'ABSENT');
  assert.equal(warm.calls.length, 1, 'cached terminal outcome retries only local journal retirement');
  assert.equal(warm.storageCalls.filter(call => call.kind === 'remove').length, 2);
  assert.ok(warm.storageCalls.filter(call => call.kind === 'remove').every(call =>
    call.key === 'uskoci.application.command.v1.' + record.accountId + '.' + record.needId));

  const cold = replayHarness();
  await cold.journal.save(record, cold.current);
  const restored = await cold.recover(record, cold.account, cold.current);
  assert.deepEqual(restored, { ok: true, podatak: { state: 'CONTENT_EXPIRED' } });
  assert.equal((await cold.journal.load(record.accountId, record.needId)).state, 'ABSENT');
  assert.deepEqual(cold.calls, [{ name: 'rpc_read_response_submit_result_with_scope_v2', args: original.submitCommand }]);
  assert.equal(cold.calls.some(call => call.name === 'rpc_submit_response_with_scope_v2'), false);
});

test('a matching message without SQLSTATE, a changed account or a different journal key cannot retire the command', async () => {
  const record = commandRecord();
  const incomplete = harness(name => {
    assert.equal(name, 'rpc_read_response_submit_result_with_scope_v2');
    const error = structuredClone(original.readReplayExpiredError);
    delete error.code;
    return originalError(error);
  });
  await incomplete.journal.save(record, incomplete.current);
  const unproven = await incomplete.recover(record, incomplete.account, incomplete.current);
  assert.equal(unproven.ok, false);
  assert.equal(incomplete.isApplicationContentExpired(unproven), false);
  assert.equal((await incomplete.journal.load(record.accountId, record.needId)).state, 'PRESENT');
  assert.equal(incomplete.storageCalls.some(call => call.kind === 'remove'), false);

  const changed = replayHarness({ afterDispatch: session => {
    session.user = { id: foreignId }; session.accountRevision++;
  } });
  await changed.journal.save(record, changed.current);
  const stale = await changed.recover(record, changed.account, changed.current);
  assert.equal(stale.ok, false);
  assert.equal(stale.kod, 'STALE_READ');
  assert.equal((await changed.journal.load(record.accountId, record.needId)).state, 'PRESENT');
  assert.equal(changed.storageCalls.some(call => call.kind === 'remove'), false);
  assert.deepEqual(changed.calls.map(call => call.name), ['rpc_read_response_submit_result_with_scope_v2']);

  const replacement = replayHarness();
  const next = commandRecord({ ...inputCommand(), clientRequestId: 'core-local-replacement-command' });
  assert.notEqual(next.command.clientRequestId, record.command.clientRequestId);
  await replacement.journal.save(next, replacement.current);
  const terminal = await replacement.applicationSelectionClientService.podnesiPrijavu(record.command);
  assert.equal(replacement.isApplicationContentExpired(terminal), true);
  const refusedClear = await replacement.recover(record, replacement.account, replacement.current, terminal);
  assert.equal(refusedClear.ok, false);
  assert.equal(refusedClear.kod, 'APPLICATION_JOURNAL_RETIRE_FAILED');
  const stillSaved = await replacement.journal.load(record.accountId, record.needId);
  assert.equal(stillSaved.state, 'PRESENT');
  assert.equal(stillSaved.record.command.clientRequestId, next.command.clientRequestId);
  assert.equal(replacement.storageCalls.some(call => call.kind === 'remove'), false);
  assert.equal(replacement.calls.length, 1);
});
