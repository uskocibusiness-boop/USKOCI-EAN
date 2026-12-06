-- Rollback of wi34_notification_preferences_pair_20261206.sql. Old clients never call the pair RPC; new clients fall back to
-- no save (the error is shown), so roll back only together with a client that writes the sets singly.
drop function if exists public.rpc_set_notification_preferences_pair_v1(uuid,jsonb,bigint,jsonb,bigint);
