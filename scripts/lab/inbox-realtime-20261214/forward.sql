-- WI-21/39: restore the existing private account activity channel's SELECT
-- policy. The application trigger and empty Broadcast already exist. This
-- package changes no application function, table, grant, row, or R10 seal.
-- Run only after confirming the intended LAB or admitted clean installer.
DO $preflight$
BEGIN
  IF to_regclass('realtime.messages') IS NULL
    OR to_regprocedure('realtime.topic()') IS NULL
    OR to_regprocedure('auth.uid()') IS NULL
    OR to_regprocedure('private.inbox_signal_v1()') IS NULL
    OR NOT (SELECT relrowsecurity FROM pg_class WHERE oid='realtime.messages'::regclass)
    OR NOT has_table_privilege('authenticated','realtime.messages','SELECT')
    OR NOT EXISTS (SELECT 1 FROM pg_trigger
      WHERE tgrelid='public.user_activity_events'::regclass
        AND tgname='user_activity_events_inbox_signal_v1' AND tgenabled='O'
        AND tgfoid='private.inbox_signal_v1()'::regprocedure)
    THEN RAISE EXCEPTION 'INBOX_REALTIME_PLATFORM_MISMATCH'; END IF;
  IF EXISTS (SELECT 1 FROM pg_policy WHERE polrelid='realtime.messages'::regclass
    AND polname<>'inbox_signal_read_v1')
    THEN RAISE EXCEPTION 'INBOX_REALTIME_UNREVIEWED_POLICY'; END IF;
  IF EXISTS (SELECT 1 FROM pg_policy WHERE polrelid='realtime.messages'::regclass
    AND polname='inbox_signal_read_v1') THEN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='realtime' AND tablename='messages'
      AND policyname='inbox_signal_read_v1' AND permissive='PERMISSIVE'
      AND cmd='SELECT' AND roles=ARRAY['authenticated']::name[] AND with_check IS NULL
      AND qual=$expected$((extension = 'broadcast'::text) AND (( SELECT realtime.topic() AS topic) = ('inbox:'::text || (( SELECT auth.uid() AS uid))::text)))$expected$)
      THEN RAISE EXCEPTION 'INBOX_REALTIME_POLICY_MISMATCH'; END IF;
    RETURN;
  END IF;
  CREATE POLICY inbox_signal_read_v1 ON realtime.messages FOR SELECT TO authenticated
    USING (realtime.messages.extension='broadcast'
      AND (SELECT realtime.topic())='inbox:' || (SELECT auth.uid())::text);
END
$preflight$;

DO $postflight$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='realtime' AND tablename='messages'
    AND policyname='inbox_signal_read_v1' AND permissive='PERMISSIVE'
    AND cmd='SELECT' AND roles=ARRAY['authenticated']::name[] AND with_check IS NULL
    AND qual=$expected$((extension = 'broadcast'::text) AND (( SELECT realtime.topic() AS topic) = ('inbox:'::text || (( SELECT auth.uid() AS uid))::text)))$expected$)
    THEN RAISE EXCEPTION 'INBOX_REALTIME_POSTFLIGHT_MISMATCH'; END IF;
END
$postflight$;
