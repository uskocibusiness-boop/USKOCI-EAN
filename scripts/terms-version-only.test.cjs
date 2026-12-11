'use strict';
// Dopuna 9 t.14/t.22: terminal Dogovor commands reach the server only with the terms version the person saw.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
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

test('current read-only SQL snapshot has the restricted legacy and public versioned ACLs', () => {
  const manifest = JSON.parse(read('supabase/schema/current/manifest.json'));
  for (const name of ['rpc_cancel_agreement', 'rpc_mark_work_done', 'rpc_confirm_completion', 'rpc_report_problem']) {
    const variants = manifest.entries.filter(e => e.schema === 'public' && e.name === name);
    assert.equal(variants.length, 2, name);
    const old = variants.find(e => !e.identity.includes('p_expected_terms_version'));
    const wrapper = variants.find(e => e.identity.includes('p_expected_terms_version'));
    assert.ok(old && wrapper, name);
    assert.deepEqual(old.acl.map(a => a.grantee).sort(), ['postgres', 'service_role'], `${name} legacy`);
    assert.deepEqual(wrapper.acl.map(a => a.grantee).sort(), ['authenticated', 'postgres', 'service_role'], `${name} wrapper`);
  }
});

test('the versionless client surface closes while versioned definer wrappers remain executable', async () => {
  const db = new PGlite();
  try {
    await db.exec(`
      create role anon; create role authenticated; create role service_role;
      create function public.rpc_cancel_agreement(uuid,text) returns text language sql as $$select 'cancel-old'::text$$;
      create function public.rpc_mark_work_done(uuid) returns text language sql as $$select 'done-old'::text$$;
      create function public.rpc_confirm_completion(uuid) returns text language sql as $$select 'confirm-old'::text$$;
      create function public.rpc_report_problem(uuid,text) returns text language sql as $$select 'problem-old'::text$$;
      create function public.rpc_cancel_agreement(uuid,text,integer) returns text language sql security definer
        as $$select public.rpc_cancel_agreement($1,$2)$$;
      create function public.rpc_mark_work_done(uuid,integer) returns text language sql security definer
        as $$select public.rpc_mark_work_done($1)$$;
      create function public.rpc_confirm_completion(uuid,integer) returns text language sql security definer
        as $$select public.rpc_confirm_completion($1)$$;
      create function public.rpc_report_problem(uuid,text,integer) returns text language sql security definer
        as $$select public.rpc_report_problem($1,$2)$$;
      revoke all on function public.rpc_cancel_agreement(uuid,text),public.rpc_mark_work_done(uuid),
        public.rpc_confirm_completion(uuid),public.rpc_report_problem(uuid,text),
        public.rpc_cancel_agreement(uuid,text,integer),public.rpc_mark_work_done(uuid,integer),
        public.rpc_confirm_completion(uuid,integer),public.rpc_report_problem(uuid,text,integer) from public;
      grant execute on function public.rpc_cancel_agreement(uuid,text),public.rpc_mark_work_done(uuid),
        public.rpc_confirm_completion(uuid),public.rpc_report_problem(uuid,text) to authenticated,service_role;
      grant execute on function public.rpc_cancel_agreement(uuid,text,integer),public.rpc_mark_work_done(uuid,integer),
        public.rpc_confirm_completion(uuid,integer),public.rpc_report_problem(uuid,text,integer) to authenticated,service_role;
    `);
    const pairs = [
      ['rpc_cancel_agreement(uuid,text)', 'rpc_cancel_agreement(uuid,text,integer)'],
      ['rpc_mark_work_done(uuid)', 'rpc_mark_work_done(uuid,integer)'],
      ['rpc_confirm_completion(uuid)', 'rpc_confirm_completion(uuid,integer)'],
      ['rpc_report_problem(uuid,text)', 'rpc_report_problem(uuid,text,integer)'],
    ];
    const allowed = async (role, signature) => (await db.query(
      'select has_function_privilege($1,$2,\'EXECUTE\') as ok', [role, `public.${signature}`])).rows[0].ok;
    for (const [oldSignature, wrapperSignature] of pairs) {
      assert.equal(await allowed('authenticated', oldSignature), true);
      assert.equal(await allowed('authenticated', wrapperSignature), true);
    }
    await db.exec(read('scripts/sql/terms_version_only_20261210.sql'));
    for (const [oldSignature, wrapperSignature] of pairs) {
      assert.equal(await allowed('authenticated', oldSignature), false, oldSignature);
      assert.equal(await allowed('anon', oldSignature), false, oldSignature);
      assert.equal(await allowed('service_role', oldSignature), true, oldSignature);
      assert.equal(await allowed('authenticated', wrapperSignature), true, wrapperSignature);
    }
    await db.exec('set role authenticated');
    assert.equal((await db.query("select public.rpc_mark_work_done('00000000-0000-4000-8000-000000000001'::uuid,1) as value")).rows[0].value,'done-old');
    await assert.rejects(db.query("select public.rpc_mark_work_done('00000000-0000-4000-8000-000000000001'::uuid)"), /permission denied/);
    await db.exec('reset role');
    await db.exec(read('scripts/sql/terms_version_only_20261210.rollback.sql'));
    for (const [oldSignature, wrapperSignature] of pairs) {
      assert.equal(await allowed('authenticated', oldSignature), true, oldSignature);
      assert.equal(await allowed('authenticated', wrapperSignature), true, wrapperSignature);
    }
  } finally { await db.close(); }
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
