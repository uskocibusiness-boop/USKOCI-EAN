'use strict';
// Dopuna 9 t.14/t.22: terminal Dogovor commands reach the server only with the terms version the person saw.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const read = (f) => fs.readFileSync(path.join(__dirname, '..', f), 'utf8');

test('clients lose direct access to the four commands without the terms version; the wrappers stay', () => {
  const s = read('scripts/sql/terms_version_only_20261210.sql');
  for (const sig of ['rpc_cancel_agreement(uuid,text)', 'rpc_mark_work_done(uuid)', 'rpc_confirm_completion(uuid)', 'rpc_report_problem(uuid,text)']) {
    assert.ok(s.includes(`revoke execute on function public.${sig} from public, anon, authenticated;`), sig);
  }
  assert.match(s, /and not w\.prosecdef\) then\n\s+raise exception 'TV_WRAPPER_NOT_DEFINER'/);
  assert.doesNotMatch(s, /revoke[^\n]*(integer\)|\(uuid,integer\))/);
  const rb = read('scripts/sql/terms_version_only_20261210.rollback.sql');
  assert.equal((rb.match(/^grant execute on function public\.rpc_/gm) || []).length, 4);
});

test('the app sends every terminal command with the shown terms version and has no versionless cancel left', () => {
  const a = read('src/data/agreementClientService.ts');
  assert.match(a, /'rpc_cancel_agreement', \{ p_agreement_id: agreementId, p_reason: reason\.trim\(\), p_expected_terms_version: expectedVersion \}/);
  assert.match(a, /rpc: 'rpc_mark_work_done', args: \{ p_agreement_id: dogovorId, p_expected_terms_version: verzija \}/);
  assert.match(a, /rpc: 'rpc_confirm_completion', args: \{ p_agreement_id: dogovorId, p_expected_terms_version: verzija \}/);
  assert.match(a, /'rpc_report_problem', \{ p_agreement_id: agreementId, p_narrative: narrative, p_expected_terms_version: expectedVersion \}/);
  for (const f of ['src/data/ports.ts', 'src/data/supabaseIzvor.ts', 'src/data/lazniIzvor.ts']) assert.doesNotMatch(read(f), /otkaziDogovor/);
  for (const f of ['scripts/lab/scenarios/cancel_edges.sql', 'scripts/lab/scenarios/time_rule.sql']) {
    assert.doesNotMatch(read(f), /rpc_cancel_agreement\(\w+,\s*'[^']*'\)/);
  }
});
