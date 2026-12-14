-- Return exactly the observed LAB preimage: existing producer/trigger and RLS,
-- without an account Broadcast SELECT policy. No application data is changed.
DO $rollback$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policy WHERE polrelid='realtime.messages'::regclass
    AND polname='inbox_signal_read_v1') THEN RETURN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='realtime' AND tablename='messages'
    AND policyname='inbox_signal_read_v1' AND permissive='PERMISSIVE'
    AND cmd='SELECT' AND roles=ARRAY['authenticated']::name[] AND with_check IS NULL
    AND qual=$expected$((extension = 'broadcast'::text) AND (( SELECT realtime.topic() AS topic) = ('inbox:'::text || (( SELECT auth.uid() AS uid))::text)))$expected$)
    THEN RAISE EXCEPTION 'INBOX_REALTIME_ROLLBACK_MISMATCH'; END IF;
  DROP POLICY inbox_signal_read_v1 ON realtime.messages;
END
$rollback$;
