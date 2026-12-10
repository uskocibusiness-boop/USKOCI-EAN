-- Rollback of dispatch_drain_20261210.sql
begin;
select cron.unschedule('uskoci_dispatch_drain');
select cron.unschedule('uskoci_cron_log_cleanup');
drop procedure private.dispatch_drain_v1(integer, integer);
CREATE OR REPLACE FUNCTION private.marketplace_tick(p_batch integer DEFAULT 25, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare expiry jsonb;dispatch jsonb;completion jsonb;export_maintenance jsonb;retention_maintenance jsonb;ai_turn_sweep jsonb;
begin
 expiry:=private.expire_lifecycle(p_at);dispatch:=private.dispatch_tick(p_batch,p_at);
 completion:=to_jsonb(public.rpc_tick_auto_completion());export_maintenance:=private.data_export_maintenance(p_batch);
 retention_maintenance:=private.retention_maintenance(p_batch);
 ai_turn_sweep:=private.ai_turn_sweep_v5(p_at);
 return jsonb_build_object('at',p_at,'expiry',expiry,'dispatch',dispatch,'completion',completion,'authoritative',true,
 'exportMaintenance',export_maintenance,'retentionMaintenance',retention_maintenance,'aiTurnSweep',ai_turn_sweep);
end $function$;
commit;
