'use strict';
// WI-62 (Dopuna 7 t.1-2, Dopuna 8 t.1): the application deadline is removed from the active system. One time rule remains.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.join(__dirname, '..');
const read = f => fs.readFileSync(path.join(root, f), 'utf8');
const forward = read('scripts/sql/wi62_response_deadline_removal_20261209.sql');
const rollback = read('scripts/sql/wi62_response_deadline_removal_20261209.rollback.sql');

test('forward package: one transaction, pinned preimages and postimages, columns, index, fact and retired variants are gone', () => {
  assert.match(forward, /^begin;$/m); assert.match(forward, /^commit;$/m);
  assert.ok((forward.match(/WI62_PREIMAGE_CHANGED/g) || []).length >= 24, 'every rewritten function is pinned before');
  assert.ok((forward.match(/WI62_POSTIMAGE_CHANGED/g) || []).length >= 24, 'and after');
  for (const sql of ['alter table public.needs drop column response_deadline;',
    'alter table private.need_publish_commands drop column response_deadline;',
    'drop index if exists public.needs_response_deadline_open_idx;',
    "delete from private.need_fact_registry where fact_key='need.response_deadline';",
    'drop function private.ai_task_response_deadline_v1(jsonb);',
    'drop function public.rpc_publish_need(uuid,timestamp with time zone);',
    'drop function public.rpc_prepare_ai_task_review(uuid,timestamp with time zone,jsonb);',
    'drop function public.rpc_prepare_ai_task_review_deadline(uuid,jsonb);',
    'drop function public.rpc_prepare_ai_task_review_deadline_taxonomy(uuid,jsonb);'])
    assert.ok(forward.includes(sql), sql);
});

test('no function body of the package reads or writes the deadline; installed builds get only a constant null', () => {
  const bodies = forward.split(/CREATE OR REPLACE FUNCTION /).slice(1).map(b => b.slice(0, b.search(/\$function\$\s*;/)));
  assert.ok(bodies.length >= 24);
  for (const body of bodies) {
    const name = body.slice(0, body.indexOf('('));
    for (const line of body.split('\n').filter(l => /response_deadline/.test(l))) {
      assert.ok(/p_response_deadline|'response_deadline', null/.test(line), `${name}: ${line.trim()}`);
    }
  }
  // The retired argument is accepted only as null, and the wire keys are constant nulls (phase 2 drops both).
  assert.match(forward, /if p_response_deadline is not null then raise exception 'RESPONSE_DEADLINE_RETIRED'/);
  assert.match(forward, /'responseDeadline',null,'acceptsApplications',s\.required_slots>s\.projected_covered,/);
  assert.doesNotMatch(forward, /RESPONSE_DEADLINE_INVALID'/);
});

test('the deadline was the replacement-dispatch fence: the one task time rule now fences it, not nothing', () => {
  for (const fn of ['requeue_changed_worker_profiles_v1', 'requeue_open_needs_for_worker_v5', 'taxonomy_signed_binding_requeue_v1',
    'rpc_withdraw_response', 'rpc_resolve_stale_response_with_scope_v2']) {
    const body = forward.split('CREATE OR REPLACE FUNCTION ').slice(1).find(b => b.slice(0, b.indexOf('(')).endsWith('.' + fn));
    assert.ok(body, fn); assert.match(body, /need_search_time_admitted_v1\(/, fn);
  }
});

test('history: only unconfirmed facts of OPEN conversations are superseded; confirmed history stays', () => {
  assert.match(forward, /f\.status<>'CONFIRMED'/);
  assert.match(forward, /c\.status='OPEN'/);
  assert.match(forward, /WI62_FACT_COUNT_UNEXPECTED/);
});

test('rollback restores the columns from recorded command results, the index, the registry row, the variants and their grants', () => {
  for (const sql of ['alter table public.needs add column response_deadline timestamptz;',
    "set response_deadline=(result->>'responseDeadline')::timestamptz",
    'create index needs_response_deadline_open_idx', "insert into private.need_fact_registry",
    'CREATE OR REPLACE FUNCTION private.ai_task_response_deadline_v1(p_facts jsonb)',
    'drop function public.rpc_publish_need_canonical(uuid,integer,bigint,timestamp with time zone,text);',
    'grant execute on function public.rpc_publish_need_canonical(uuid,integer,bigint,timestamp with time zone,text) to authenticated;'])
    assert.ok(rollback.includes(sql), sql);
});

test('the app no longer has a deadline: no contract, no fact, no "Prijave do", no switch', () => {
  assert.equal(fs.existsSync(path.join(root, 'src/contracts/taskApplicationDeadline.ts')), false);
  for (const f of ['src/contracts/needFactsV2.ts', 'src/data/aiTaskReviewClientService.ts', 'src/ui/objava/ReviewDetail.tsx',
    'src/ui/objava/reviewFacts.ts', 'src/ui/v2/PublicNeedPresentation.tsx', 'src/app/(app)/prilike/[id].tsx',
    'src/app/(app)/prilike/[id]/prijava.tsx', 'src/data/supabaseIzvor.ts', 'src/contracts/projections.ts', 'src/data/publicationClientService.ts']) {
    const text = read(f);
    assert.doesNotMatch(text, /need\.response_deadline|rokZaPrijaveIso|Prijave do|Rok za prijave|APPLICATION_DEADLINE_V1|deadlineWords/, f);
  }
  assert.doesNotMatch(read('supabase/functions/uskoci-ai-interview/index.ts'), /need\.response_deadline|Rok za prijave/);
});
