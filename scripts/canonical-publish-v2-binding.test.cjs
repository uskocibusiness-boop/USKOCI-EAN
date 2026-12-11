'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const sql = fs.readFileSync(path.join(__dirname, 'sql', 'canonical_publish_v2_binding_20261211.candidate.sql'), 'utf8');
const definition = sql.slice(sql.indexOf('CREATE OR REPLACE FUNCTION'), sql.lastIndexOf('COMMIT;')).trim();
const need = '00000000-0000-4000-8000-000000000001';
const owner = '00000000-0000-4000-8000-000000000002';

test('direct canonical publication requires accepted V2 scope for the exact draft revision', async () => {
  assert.match(sql, /CANONICAL_V2_BINDING_SOURCE_ONLY/);
  const db = new PGlite();
  try {
    await db.exec(`
      create schema auth; create schema private; create schema extensions;
      create function auth.uid() returns uuid language sql stable as
        $$select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid$$;
      create function extensions.digest(bytea, text) returns bytea language sql immutable as 'select sha256($1)';
      create table public.needs(id uuid primary key, requester_account_id uuid not null,
        status text not null, revision integer not null, schedule_kind text,
        starts_at timestamptz, execution_location_mode text not null);
      create table private.need_publish_commands(requester_account_id uuid, client_request_id text,
        request_hash text, result jsonb, primary key(requester_account_id, client_request_id));
      create table private.work_taxonomy_categories(state text, node_kind text);
      create table private.need_publication_decisions(decision_sequence bigint);
      create table private.publication_policy_bundles(id uuid);
      create function private.need_publication_context(uuid, integer, uuid) returns jsonb
        language sql as $$select '{"kind":"READY"}'::jsonb$$;
      create function private.taxonomy_need_scope_admitted_v2(uuid, text) returns boolean
        language sql as $$select false$$;
      create function private.need_publication_fingerprint_snapshot(uuid) returns jsonb
        language sql as $$select '{"needRevision":1,"publicMediaRefs":[]}'::jsonb$$;
      insert into public.needs values ('${need}', '${owner}', 'DRAFT', 1, 'FLEXIBLE', null, 'STATIONARY');
      insert into private.work_taxonomy_categories values ('ESTABLISHED', 'ROOT');
    `);
    await db.exec(definition);
    await db.exec(`select set_config('request.jwt.claim.sub', '${owner}', false)`);
    await assert.rejects(
      db.exec(`select public.rpc_publish_need_canonical('${need}', 1, 1, null, 'test-command-0001')`),
      /TASK_REVIEW_BINDING_REQUIRED/,
    );
    await db.exec(`create or replace function private.taxonomy_need_scope_admitted_v2(uuid, text)
      returns boolean language sql as $$select true$$`);
    await assert.rejects(
      db.exec(`select public.rpc_publish_need_canonical('${need}', 1, 1, null, 'test-command-0002')`),
      error => {
        assert.doesNotMatch(String(error), /TASK_REVIEW_BINDING_REQUIRED/);
        assert.match(String(error), /PUBLICATION_DECISION_NOT_FOUND/);
        return true;
      },
    );
  } finally {
    await db.close();
  }
});
