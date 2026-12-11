'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const root = path.join(__dirname, '../../..');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');

test('native pin postimage seal rejects function metadata, relation, constraint, index and trigger drift', async () => {
  const db = new PGlite();
  const guard = fs.readFileSync(path.join(__dirname, 'postimage-guard.sql'), 'utf8')
    .replace(/^BEGIN READ ONLY;\s*/, '').replace(/\s*COMMIT;\s*$/, '');
  try {
    await db.exec(`CREATE SCHEMA private; CREATE SCHEMA extensions;
      CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
      CREATE FUNCTION extensions.digest(text,text) RETURNS bytea LANGUAGE sql IMMUTABLE AS $$
        SELECT sha256(convert_to($1,'UTF8'))$$;
      CREATE TABLE public.ai_conversations(id uuid PRIMARY KEY);
      CREATE TABLE public.ai_messages(id uuid PRIMARY KEY,conversation_id uuid,role text);
      CREATE TABLE private.ai_task_reviews(id uuid PRIMARY KEY,conversation_id uuid);
      CREATE TABLE private.ai_task_review_commands(review_id uuid,state text);
      SET check_function_bodies=off;`);
    await db.exec(read('supabase/migrations/20261211010000_need_confirmed_pin_event.sql'));
    await db.exec(read('scripts/sql/ai04_confirmed_pin_durable_result_20261211.candidate.sql'));
    await db.exec(guard);
    const drifts = [
      ['ALTER FUNCTION public.rpc_get_ai_confirmed_pin_state(uuid) COST 50', /LAB_RUNTIME_POST_FUNCTION_DRIFT/],
      ['ALTER FUNCTION private.ai_pin_guard_review() SECURITY INVOKER', /LAB_RUNTIME_POST_FUNCTION_DRIFT/],
      ['ALTER TABLE private.ai_confirmed_pin_results ALTER COLUMN created_at SET DEFAULT now()', /LAB_RUNTIME_PIN_FULL_SURFACE_DRIFT/],
      ['ALTER TABLE private.ai_confirmed_pin_results ALTER COLUMN description_depends DROP NOT NULL', /LAB_RUNTIME_PIN_FULL_SURFACE_DRIFT/],
      ['ALTER TABLE private.ai_confirmed_pin_pending ADD COLUMN unreviewed_payload jsonb', /LAB_RUNTIME_PIN_FULL_SURFACE_DRIFT/],
      ['ALTER TABLE private.ai_confirmed_pin_results DROP CONSTRAINT ai_confirmed_pin_results_assistant_message_check', /LAB_RUNTIME_PIN_FULL_SURFACE_DRIFT/],
      ['DROP INDEX public.ai_messages_pin_event_once', /LAB_RUNTIME_PIN_FULL_SURFACE_DRIFT/],
      ['ALTER TABLE private.ai_task_reviews DISABLE TRIGGER ai_pin_guard_review_insert', /LAB_RUNTIME_PIN_FULL_SURFACE_DRIFT/],
      ['GRANT SELECT ON private.ai_confirmed_pin_pending TO authenticated', /LAB_RUNTIME_PIN_FULL_SURFACE_DRIFT/],
    ];
    for (const [mutation, error] of drifts) {
      await db.exec('BEGIN;');
      await db.exec(mutation);
      await assert.rejects(db.exec(guard), error, mutation);
      await db.exec('ROLLBACK;');
      await db.exec(guard);
    }
  } finally { await db.close(); }
});
