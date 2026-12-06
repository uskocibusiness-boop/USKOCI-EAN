-- Rollback of wi39_inbox_signal_20261206.sql: back to no trigger, no realtime.messages policy (preimage).
drop policy if exists inbox_signal_read_v1 on realtime.messages;
drop trigger if exists user_activity_events_inbox_signal_v1 on public.user_activity_events;
drop function if exists private.inbox_signal_v1();
