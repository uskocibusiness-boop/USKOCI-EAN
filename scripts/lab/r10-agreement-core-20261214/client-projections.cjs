'use strict';
// Original CORE SQL outputs pass through production services and recovery.
// Only the authenticated transport/session is replaced; positive documents
// are never reconstructed from expected client fields.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { createHarness } = require('../../ux-component-harness.cjs');
const file = process.env.USKOCI_AGREEMENT_CORE_PROJECTIONS_PROOF;
assert.ok(file, 'The same run must provide its original CORE SQL proof');
const proof = JSON.parse(fs.readFileSync(file, 'utf8'));
assert.equal(proof.status, 'PASS');
const projections = proof.clientProjections, p = projections.agreements;
assert.ok(p && p.workspace && p.workspaceBefore && p.page && p.groups && p.groupsRequest);
const account = { accountId: p.accountId, accountRevision: 41 };

function transport({ workspace = p.workspace, page = p.page, groups = p.groups,
  commandRow = p.changeReadback, commandError = null, status = null, readerAccountId = account.accountId } = {}) {
  const calls = [];
  const reader = { ...account, accountId: readerAccountId };
  const session = { user: { id: reader.accountId }, accountRevision: reader.accountRevision, sessionEpoch: 1 };
  const result = value => {
    const promise = Promise.resolve(structuredClone(value));
    promise.abortSignal = () => promise;
    return promise;
  };
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => session, onAccountChange: () => () => {} },
    'src/lib/vreme.ts': { vreme: value => value },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({
      auth: { getUser: async () => ({ data: { user: { id: reader.accountId } }, error: null }) },
      rpc(name, args) {
        calls.push({ name, args });
        if (name === 'rpc_get_agreement_workspace') {
          assert.deepEqual(args, { p_agreement_id: p.agreementId });
          return result({ data: workspace, error: null });
        }
        if (name === 'rpc_list_my_agreements_page') {
          assert.deepEqual(args, { p_scope: p.pageRequest.scope, p_limit: p.pageRequest.limit,
            p_before_at: p.pageRequest.cursor?.at ?? null, p_before_id: p.pageRequest.cursor?.id ?? null });
          return result({ data: page, error: null });
        }
        if (name === 'rpc_list_my_agreement_groups_page') {
          const request = groups === p.groupsAllCore ? p.groupsAllCoreRequest
            : groups === p.groupsMixed ? p.groupsMixedRequest : p.groupsRequest;
          assert.deepEqual(args, { p_view: request.view, p_limit: request.limit, p_cursor: request.cursor });
          return result({ data: groups, error: null });
        }
        if (name === 'rpc_propose_agreement_change_v2') {
          assert.deepEqual(args, p.changeCommand);
          return result({ data: null, error: p.changeReplayError });
        }
        if (name === 'rpc_get_retention_execution_status') {
          assert.deepEqual(args, {});
          assert.ok(status);
          return result({ data: status, error: null });
        }
        assert.fail('Unexpected RPC: ' + name);
      },
      from(name) {
        assert.equal(name, 'agreement_change_proposals');
        const filters = [];
        const query = {
          select(fields) { assert.equal(fields, 'id,agreement_id,base_version,proposed_by_account_id,status'); return query; },
          eq(key, value) { filters.push([key, value]); return query; },
          abortSignal() { return query; },
          maybeSingle() {
            assert.deepEqual(filters, [['agreement_id', p.agreementId], ['proposed_by_account_id', account.accountId],
              ['client_request_id', p.changeCommand.p_client_request_id]]);
            calls.push({ name: 'agreement_change_proposals', filters });
            return result({ data: commandRow, error: commandError });
          },
        };
        return query;
      },
    }) },
  });
  return { ...h, calls, session };
}

function assertRetained(row, original = p.workspace) {
  assert.ok(original && original.id === p.agreementId, 'Use the exact original document from this read surface');
  assert.equal(row.id, p.agreementId);
  assert.equal(row.stanje, 'COMPLETED');
  assert.deepEqual(row.coreRetention, p.workspace.coreRetention);
  // The compact legacy page intentionally omits source IDs; workspace and
  // grouped reads supply them. Never invent a field absent from that RPC.
  assert.equal(row.izvor.zadatakId, original.needId ?? null);
  assert.equal(row.izvor.prijavaId, original.applicationId ?? null);
  assert.equal(row.cena.prikaz, '');
  assert.equal(row.osnovaCene, null);
  assert.equal(row.prihvacenObim ?? null, null);
  assert.equal(row.pocinje, null);
  assert.equal(row.izmenaCeka, null);
  assert.equal(row.kontakt.lokacijaPostoji, false);
  assert.equal(row.kontakt.tacnaLokacija, null);
  assert.equal(row.ocenaMoguca, false);
  assert.equal(row.pokrivenost.popunjeno, p.workspace.coreRetention.coveredSlots);
  assert.equal(row.ucesnici.filter(person => person.viSte && person.id === account.accountId).length, 1);
}

test('original Agreement workspace keeps basic identity after actual minimization and refuses contradictory retained content', async () => {
  assert.equal(p.workspace.needId, p.needId, 'Workspace retains the original task identity');
  assert.ok(p.workspace.applicationId, 'Workspace retains the original selected application');
  const before = transport({ workspace: p.workspaceBefore });
  const activeProjection = await before.load('src/data/agreementClientService.ts').agreementClientService.dogovor(p.agreementId);
  assert.equal(activeProjection.coreRetention, undefined);
  assert.ok(activeProjection.cena.prikaz);
  assert.equal(activeProjection.id, p.agreementId);
  const h = transport();
  const row = await h.load('src/data/agreementClientService.ts').agreementClientService.dogovor(p.agreementId);
  assertRetained(row);
  assert.deepEqual(row.ucesnici.map(person => [person.id, person.profilId, person.ime]),
    activeProjection.ucesnici.map(person => [person.id, person.profilId, person.ime]));
  for (const change of [
    value => { value.terms = structuredClone(p.workspaceBefore.terms); },
    value => { value.coreRetention.calendarYears = 1; },
    value => { value.ratingDue = true; },
    value => { value.actionState.canProposeChange = true; },
  ]) {
    const invalid = structuredClone(p.workspace); change(invalid);
    const bad = transport({ workspace: invalid });
    await assert.rejects(() => bad.load('src/data/agreementClientService.ts').agreementClientService.dogovor(p.agreementId));
  }
});

test('original paged and grouped Agreement reads preserve history and never borrow retired terms for the group summary', async () => {
  const h = transport(), service = h.load('src/data/agreementClientService.ts').agreementClientService;
  const rows = await service.mojiDogovori({ scope: p.pageRequest.scope });
  assertRetained(rows.find(item => item.id === p.agreementId), p.page.items.find(item => item.id === p.agreementId));
  const page = await service.mojiDogovoriStrana(p.groupsRequest);
  const target = page.items.find(group => group.items.some(item => item.id === p.agreementId));
  assert.ok(target, 'Original group identity must remain readable');
  assertRetained(target.items.find(item => item.id === p.agreementId),
    p.groups.groups.flatMap(group => group.items).find(item => item.id === p.agreementId));
  const { agreementTaskSummary } = h.load('src/ui/agreements/agreementTaskModel.ts');
  const summary = agreementTaskSummary(target);
  assert.ok(summary.retainedCount > 0);
  const live = target.items.filter(item => ['CONFIRMED', 'AWAITING_REQUESTER', 'COMPLETED'].includes(item.stanje));
  const termsRetained = live.length > 0 && live.every(item => item.coreRetention);
  assert.equal(summary.retainedOnly, target.items.every(item => item.coreRetention));
  assert.equal(summary.termsRetained, termsRetained);
  if (termsRetained) {
    assert.equal(summary.termsAgreement, null);
    assert.equal(summary.total, null);
  } else {
    assert.ok(summary.termsAgreement && !summary.termsAgreement.coreRetention);
  }
  if (p.groupsMixed) {
    const mixed = transport({ groups: p.groupsMixed });
    const actual = await mixed.load('src/data/agreementClientService.ts').agreementClientService.mojiDogovoriStrana(p.groupsMixedRequest);
    const group = actual.items.find(item => item.items.some(row => row.id === p.agreementId));
    assert.ok(group && group.items.some(row => !row.coreRetention));
    const value = mixed.load('src/ui/agreements/agreementTaskModel.ts').agreementTaskSummary(group);
    assert.equal(value.retainedOnly, false);
    assert.ok(value.termsAgreement && !value.termsAgreement.coreRetention);
    assert.equal(value.retainedCount, group.items.filter(row => row.coreRetention).length);
  }
  assert.ok(p.groupsAllCore && p.groupsAllCoreRequest && p.groupsAllCoreAccountId,
    'The actual all-retained group is required with its own original account');
  const all = transport({ groups: p.groupsAllCore, readerAccountId: p.groupsAllCoreAccountId });
  const allPage = await all.load('src/data/agreementClientService.ts').agreementClientService.mojiDogovoriStrana(p.groupsAllCoreRequest);
  assert.ok(allPage.items.length > 0);
  for (const group of allPage.items) {
    assert.ok(group.items.length > 0 && group.items.every(row => row.coreRetention));
    assert.ok(group.items.every(row => row.ucesnici.some(person => person.viSte && person.id === p.groupsAllCoreAccountId)));
    const value = all.load('src/ui/agreements/agreementTaskModel.ts').agreementTaskSummary(group);
    assert.equal(value.retainedOnly, true);
    assert.equal(value.termsRetained, true);
    assert.equal(value.termsAgreement, null);
    assert.equal(value.total, null);
    assert.equal(value.placeText, '');
    assert.equal(value.filled, group.items.reduce((sum, row) => sum + row.coreRetention.coveredSlots, 0));
  }
});

function originalChange() {
  const input = p.changeCommand, patch = input.p_patch, delta = {};
  const fields = { price_rsd: 'cenaIznos', currency: 'cenaValuta', scope_note: 'obim',
    proposed_start_at: 'pocetakIso', proposed_end_at: 'krajIso' };
  for (const [key, value] of Object.entries(patch)) {
    assert.ok(fields[key], 'The original command must be a supported production change field');
    delta[fields[key]] = value;
  }
  return { dogovorId: input.p_agreement_id, ocekivanaVerzija: input.p_expected_version,
    izmena: delta, razlog: input.p_reason, clientRequestId: input.p_client_request_id };
}

test('expired replay remains distinct from refusal and the original command identity recovers without resubmission', async () => {
  assert.equal(p.changeReplayError.code, '55000');
  assert.equal(p.changeReplayError.message, 'AGREEMENT_CONTENT_EXPIRED');
  assert.ok(p.changeReadback && p.changeReadback.id);
  const h = transport(), module = h.load('src/data/agreementClientService.ts');
  const command = { kind: 'PROPOSE', value: originalChange() };
  const expired = await module.agreementChangeService.propose(command.value, account);
  assert.equal(expired.ok, false);
  assert.equal(expired.kod, 'AGREEMENT_CONTENT_EXPIRED');
  assert.equal(module.knownAgreementChangeRefusal(expired.kod), false);
  const snapshot = await module.agreementChangeService.read(p.agreementId, account);
  assert.equal(snapshot.ok, true);
  assert.deepEqual(snapshot.podatak.coreRetention, p.workspace.coreRetention);
  assert.equal(snapshot.podatak.terms, null);
  assert.deepEqual(snapshot.podatak.proposals, []);
  const model = h.load('src/ui/agreements/agreementActionsModel.ts');
  const journal = model.journalFor(model.normalizeAgreementCommand(command));
  assert.deepEqual(model.parseJournal(JSON.stringify(journal), p.agreementId), journal,
    'The original SQL command must satisfy the same UUID journal contract as the application');
  const writes = [];
  const storage = { getItem: async () => JSON.stringify(journal), setItem: async () => assert.fail('No new journal write'),
    removeItem: async key => writes.push(key) };
  const { AgreementActionsController } = h.load('src/ui/agreements/AgreementActionsController.ts');
  const controller = new AgreementActionsController({ agreementId: p.agreementId, account, current: () => true,
    storage, service: module.agreementChangeService });
  const before = h.calls.filter(call => call.name === 'rpc_propose_agreement_change_v2').length;
  await controller.load();
  assert.equal(controller.snapshot().phase, 'CONFIRMED');
  assert.equal(controller.snapshot().canRetry, false);
  assert.equal(writes.length, 0);
  await controller.acknowledge();
  assert.equal(controller.snapshot().phase, 'READY');
  assert.deepEqual(writes, [controller.key]);
  await controller.submit(command);
  assert.equal(h.calls.filter(call => call.name === 'rpc_propose_agreement_change_v2').length, before);
  controller.dispose();

  // A missing readback is not a fabricated success or rejection. The canonical
  // minimized Agreement closes replay; a transport failure still cannot clear.
  for (const [error, expected] of [[null, 'RETAINED'], [{ message: 'unavailable' }, 'UNKNOWN']]) {
    const negative = transport({ commandRow: null, commandError: error });
    let clears = 0;
    const Engine = negative.load('src/ui/agreements/AgreementActionsController.ts').AgreementActionsController;
    const engine = new Engine({ agreementId: p.agreementId, account, current: () => true,
      storage: { getItem: async () => JSON.stringify(journal), setItem: async () => assert.fail('No resubmission'),
        removeItem: async () => { clears++; } } });
    await engine.load();
    assert.equal(engine.snapshot().phase, expected);
    assert.equal(engine.snapshot().canRetry, false);
    assert.equal(clears, 0);
    if (error) { await engine.acknowledge(); assert.equal(clears, 0); }
    engine.dispose();
  }
});

test('original V6 retention capability admits only completed three-year core content', async () => {
  assert.ok(projections.retentionReaderAccountId);
  for (const [name, enabled] of [['retentionStatusDisabled', false], ['retentionStatusEnabled', true]]) {
    const raw = projections[name];
    assert.ok(raw && raw.engineVersion === 'R10_RETENTION_V6');
    const h = transport({ status: raw, readerAccountId: projections.retentionReaderAccountId });
    const result = await h.load('src/data/retentionPolicyClientService.ts').retentionPolicyClientService.readExecutionStatus();
    assert.equal(result.ok, true, JSON.stringify(result));
    const core = result.podatak.datasets.find(item => item.dataset === 'AGREEMENT_CORE');
    assert.ok(core);
    assert.equal(core.ready, enabled);
    assert.equal(core.calendarYears, 3);
    assert.equal(core.calendarZone, 'UTC');
    assert.equal(core.scope, 'PROVEN_COMPLETED_ONLY');
  }
  for (const change of [
    row => { row.datasets.at(-1).calendarYears = 1; },
    row => { row.datasets.at(-1).scope = 'ALL_TERMINAL'; },
    row => { row.datasets.at(-1).calendarZone = 'Europe/Belgrade'; },
  ]) {
    const raw = structuredClone(projections.retentionStatusEnabled); change(raw);
    const h = transport({ status: raw, readerAccountId: projections.retentionReaderAccountId });
    const result = await h.load('src/data/retentionPolicyClientService.ts').retentionPolicyClientService.readExecutionStatus();
    assert.equal(result.ok, false);
    assert.equal(result.kod, 'RETENTION_EXECUTION_INVALID_RESPONSE');
  }
});
