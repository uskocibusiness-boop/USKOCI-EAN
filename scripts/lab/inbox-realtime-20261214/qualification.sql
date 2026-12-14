-- Run inside a caller-owned transaction after forward.sql, then ROLLBACK.
-- Uses only two synthetic, unowned topics. No user account, task, application,
-- notification delivery or external message is created. A rolled-back
-- realtime.send never delivers this diagnostic Broadcast.
SELECT realtime.send('{}'::jsonb,'changed','inbox:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
SELECT set_config('realtime.topic','inbox:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
SET LOCAL ROLE authenticated;
DO $own_account$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM realtime.messages
    WHERE topic='inbox:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' AND extension='broadcast')
    THEN RAISE EXCEPTION 'INBOX_REALTIME_OWN_ACCOUNT_DENIED'; END IF;
END
$own_account$;
RESET ROLE;

SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
SET LOCAL ROLE authenticated;
DO $other_account$
BEGIN
  IF EXISTS (SELECT 1 FROM realtime.messages
    WHERE topic='inbox:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')
    THEN RAISE EXCEPTION 'INBOX_REALTIME_OTHER_ACCOUNT_ALLOWED'; END IF;
END
$other_account$;
RESET ROLE;

SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
SELECT set_config('realtime.topic','agreement:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
SET LOCAL ROLE authenticated;
DO $other_topic$
BEGIN
  IF EXISTS (SELECT 1 FROM realtime.messages
    WHERE topic='inbox:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')
    THEN RAISE EXCEPTION 'INBOX_REALTIME_OTHER_TOPIC_ALLOWED'; END IF;
END
$other_topic$;
RESET ROLE;

SELECT set_config('request.jwt.claim.sub','',true);
SELECT set_config('realtime.topic','inbox:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
SET LOCAL ROLE anon;
DO $anonymous$
BEGIN
  IF EXISTS (SELECT 1 FROM realtime.messages
    WHERE topic='inbox:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')
    THEN RAISE EXCEPTION 'INBOX_REALTIME_ANONYMOUS_ALLOWED'; END IF;
END
$anonymous$;
RESET ROLE;
