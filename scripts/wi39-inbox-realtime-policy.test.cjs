'use strict';
// Execute the restored existing policy. Stub Auth/Realtime are explicitly not
// a hosted socket, device, or a provider delivery proof.
const test = require('node:test'), assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const root = path.resolve(__dirname, '..');
const read = file => fs.readFileSync(path.join(root, 'scripts/lab/inbox-realtime-20261214', file), 'utf8');
const forward = read('forward.sql'), rollback = read('rollback.sql');
const A = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', B = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
async function setup() {
  const db = new PGlite();
  await db.exec(`CREATE ROLE authenticated; CREATE ROLE anon;
    CREATE SCHEMA auth; CREATE SCHEMA realtime; CREATE SCHEMA private;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
      SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    CREATE FUNCTION realtime.topic() RETURNS text LANGUAGE sql STABLE AS $$
      SELECT current_setting('realtime.topic',true) $$;
    CREATE TABLE realtime.messages(extension text NOT NULL);
    ALTER TABLE realtime.messages ENABLE ROW LEVEL SECURITY;
    GRANT USAGE ON SCHEMA auth,realtime TO authenticated,anon;
    GRANT SELECT ON realtime.messages TO authenticated,anon;
    INSERT INTO realtime.messages VALUES ('broadcast'),('presence');
    CREATE TABLE public.user_activity_events(id uuid);
    CREATE FUNCTION private.inbox_signal_v1() RETURNS trigger LANGUAGE plpgsql AS $$
      BEGIN RETURN NULL; END $$;
    CREATE TRIGGER user_activity_events_inbox_signal_v1 AFTER INSERT ON public.user_activity_events
      FOR EACH ROW EXECUTE FUNCTION private.inbox_signal_v1();`);
  return db;
}
async function authorizedRows(db, role, account, topic) {
  await db.query("SELECT set_config('request.jwt.claim.sub',$1,false),set_config('realtime.topic',$2,false)", [account, topic]);
  await db.exec(`SET ROLE ${role}`);
  try { return (await db.query('SELECT extension FROM realtime.messages ORDER BY extension')).rows; }
  finally { await db.exec('RESET ROLE'); }
}
test('restored policy admits only the authenticated recipient Broadcast; rollback and replay preserve the producer', async () => {
  const db = await setup();
  try {
    assert.deepEqual(await authorizedRows(db, 'authenticated', A, 'inbox:' + A), [], 'missing policy denies the current LAB channel');
    const before = (await db.query("SELECT pg_get_functiondef('private.inbox_signal_v1()'::regprocedure) AS source")).rows;
    await db.exec(forward);
    await db.exec(forward);
    assert.deepEqual(await authorizedRows(db, 'authenticated', A, 'inbox:' + A), [{ extension: 'broadcast' }]);
    assert.deepEqual(await authorizedRows(db, 'authenticated', B, 'inbox:' + A), []);
    assert.deepEqual(await authorizedRows(db, 'authenticated', A, 'agreement:' + A), []);
    assert.deepEqual(await authorizedRows(db, 'anon', '', 'inbox:' + A), []);
    assert.deepEqual(await authorizedRows(db, 'authenticated', '', 'inbox:' + A), []);
    await db.exec(rollback);
    assert.deepEqual(await authorizedRows(db, 'authenticated', A, 'inbox:' + A), []);
    await db.exec(rollback);
    await db.exec(forward);
    assert.deepEqual((await db.query("SELECT pg_get_functiondef('private.inbox_signal_v1()'::regprocedure) AS source")).rows, before);
    assert.equal((await db.query("SELECT count(*)::int AS n FROM pg_trigger WHERE tgname='user_activity_events_inbox_signal_v1' AND tgenabled='O'")).rows[0].n, 1);
  } finally { await db.close(); }
});
test('unexpected policy or a disabled producer is rejected without silently widening access', async () => {
  const db = await setup();
  try {
    await db.exec('CREATE POLICY unexpected ON realtime.messages FOR SELECT TO authenticated USING (true)');
    await assert.rejects(db.exec(forward), /INBOX_REALTIME_UNREVIEWED_POLICY/);
    await db.exec('DROP POLICY unexpected ON realtime.messages');
    await db.exec('ALTER TABLE public.user_activity_events DISABLE TRIGGER user_activity_events_inbox_signal_v1');
    await assert.rejects(db.exec(forward), /INBOX_REALTIME_PLATFORM_MISMATCH/);
    await db.exec('ALTER TABLE public.user_activity_events ENABLE TRIGGER user_activity_events_inbox_signal_v1');
    await db.exec('CREATE POLICY inbox_signal_read_v1 ON realtime.messages FOR SELECT TO authenticated USING (true)');
    await assert.rejects(db.exec(forward), /INBOX_REALTIME_POLICY_MISMATCH/);
    await assert.rejects(db.exec(rollback), /INBOX_REALTIME_ROLLBACK_MISMATCH/);
  } finally { await db.close(); }
});
