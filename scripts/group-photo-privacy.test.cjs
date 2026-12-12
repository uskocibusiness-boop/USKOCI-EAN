'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const forward = fs.readFileSync(path.join(__dirname, 'sql/group_photo_privacy_20261212.candidate.sql'), 'utf8');
const rollback = fs.readFileSync(path.join(__dirname, 'sql/group_photo_privacy_20261212.rollback.sql'), 'utf8');
const account = '00000000-0000-4000-8000-000000000001';
const generation = '00000000-0000-4000-8000-000000000002';
const asset = '00000000-0000-4000-8000-000000000003';
const pathName = `${account}/group-v5/${asset}/abc.jpg`;

function definition(name) {
  const start = forward.indexOf(`CREATE OR REPLACE FUNCTION ${name}(`);
  assert.notEqual(start, -1, name);
  const end = forward.indexOf('$function$;', start);
  assert.notEqual(end, -1, name);
  return forward.slice(start, end + '$function$;'.length);
}

test('group photo is in closure/export inventories, and rollback restores complete bodies', () => {
  assert.match(forward, /GROUP_PHOTO_PRIVACY_SOURCE_ONLY/);
  assert.match(rollback, /GROUP_PHOTO_PRIVACY_ROLLBACK_SOURCE_ONLY/);
  const relations = definition('private.closure_redaction_relations_v5');
  assert.ok(relations.indexOf("'private.group_messages_v5'") < relations.indexOf("'private.group_photo_uploads_v5'"));
  assert.match(definition('private.closure_redaction_scope_v5'), /'private\.group_photo_uploads_v5'.*'t\.account_id=\$1'/s);
  assert.match(definition('private.closure_redaction_patch_v5'), /'photo_asset_id',null/);
  assert.match(definition('private.data_export_dataset_catalog'), /"key": "ownGroupPhotos".*"dataClass": "MEDIA_OBJECTS"/s);
  assert.match(definition('private.data_export_snapshot'), /from private\.group_photo_uploads_v5 t where t\.account_id=p_account_id/);
  assert.match(definition('private.closure_blockers_v5'), /private\.group_photo_uploads_v5 where account_id=a and dispatch_state='DISPATCHING'/);
  assert.match(definition('public.rpc_start_account_closure_execution'), /union select 'profile-media',storage_path from private\.group_photo_uploads_v5 where account_id=u/);
  for (const name of [
    'private.closure_redaction_relations_v5', 'private.closure_redaction_scope_v5',
    'private.closure_redaction_patch_v5', 'private.data_export_dataset_catalog',
    'private.data_export_snapshot', 'private.closure_blockers_v5',
    'public.rpc_start_account_closure_execution',
  ]) assert.match(rollback, new RegExp(`CREATE OR REPLACE FUNCTION ${name.replaceAll('.', '\\.')}\\(`));
});

test('group Storage object is immutable until an exact dispatched closure action', async () => {
  const db = new PGlite();
  try {
    await db.exec(`create role anon; create role authenticated; create role service_role;
      create schema private; create schema storage;
      create table private.group_photo_uploads_v5(id uuid primary key,account_id uuid,storage_path text,dispatch_state text);
      create table private.closure_executions_v5(generation uuid,account_id uuid,state text);
      create table private.closure_actions_v5(generation uuid,account_id uuid,kind text,state text,bucket text,object_path text);
      create table storage.objects(id uuid primary key,bucket_id text,name text,last_accessed_at timestamptz,metadata jsonb);
      create function private.closure_account_key(uuid) returns bigint language sql as $$select 1::bigint$$;
      create function private.media_evidence_key_v5(uuid) returns bigint language sql as $$select 2::bigint$$;
      create function private.closure_assert_current_v5(private.closure_executions_v5) returns void language sql as $$select$$;
      create function private.closure_erasure_media_protected_v5(uuid,text) returns boolean language sql as $$select false$$;
      insert into private.group_photo_uploads_v5 values('${asset}','${account}','${pathName}','SETTLED');
      insert into storage.objects values('${asset}','profile-media','${pathName}',now(),'{}');`);
    const guardStart = forward.indexOf('CREATE FUNCTION private.group_photo_storage_guard_v5()');
    const guardEnd = forward.indexOf('FOR EACH ROW EXECUTE FUNCTION private.group_photo_storage_guard_v5();', guardStart);
    assert.notEqual(guardStart, -1);
    await db.exec(forward.slice(guardStart, guardEnd + 'FOR EACH ROW EXECUTE FUNCTION private.group_photo_storage_guard_v5();'.length));
    await assert.rejects(db.exec(`update storage.objects set metadata='{"changed":true}' where id='${asset}'`), /MEDIA_ASSET_IMMUTABLE/);
    await assert.rejects(db.exec(`delete from storage.objects where id='${asset}'`), /MEDIA_ASSET_IMMUTABLE/);
    await db.exec(`insert into private.closure_executions_v5 values('${generation}','${account}','EXECUTING');
      insert into private.closure_actions_v5 values('${generation}','${account}','STORAGE_DELETE','DISPATCHED','profile-media','${pathName}');`);
    await db.exec(`delete from storage.objects where id='${asset}'`);
    assert.equal((await db.query(`select count(*)::int n from storage.objects`)).rows[0].n, 0);
  } finally { await db.close(); }
});
