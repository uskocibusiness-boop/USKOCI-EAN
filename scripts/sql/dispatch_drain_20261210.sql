-- Dopuna 10 t.12 (owner): no business wait between technical chunks. One notification chunk per transaction stays (about two
-- shared-lock-table entries per recipient, measured: 94 recipients -> 189 advisory locks), but the chunks now follow each other
-- while there is work: private.dispatch_drain_v1 runs dispatch_tick transaction after transaction (COMMIT between them) for up to
-- 50 s, started every 10 s by pg_cron; one drain at a time (session advisory lock). marketplace_tick keeps the minute housekeeping.
begin;
do $g$ begin if md5(pg_get_functiondef('private.marketplace_tick(integer,timestamp with time zone)'::regprocedure)) is distinct from '14a5c035e4fce70b1e2a3d1084d19c5f' then raise exception 'DD_PREIMAGE_CHANGED'; end if; end $g$;
CREATE OR REPLACE FUNCTION private.marketplace_tick(p_batch integer DEFAULT 25, p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare expiry jsonb;dispatch jsonb;completion jsonb;export_maintenance jsonb;retention_maintenance jsonb;ai_turn_sweep jsonb;
begin
 expiry:=private.expire_lifecycle(p_at);
 -- Dopuna 10 t.12: the dispatch runs in its own job (private.dispatch_drain_v1), chunk after chunk while there is work.
 dispatch:=jsonb_build_object('status','OWN_JOB');
 completion:=to_jsonb(public.rpc_tick_auto_completion());export_maintenance:=private.data_export_maintenance(p_batch);
 retention_maintenance:=private.retention_maintenance(p_batch);
 ai_turn_sweep:=private.ai_turn_sweep_v5(p_at);
 return jsonb_build_object('at',p_at,'expiry',expiry,'dispatch',dispatch,'completion',completion,'authoritative',true,
 'exportMaintenance',export_maintenance,'retentionMaintenance',retention_maintenance,'aiTurnSweep',ai_turn_sweep);
end $function$;
-- No SET clause and no SECURITY DEFINER: both forbid COMMIT inside a procedure. Every name is schema-qualified; it runs as the
-- cron job owner.
CREATE OR REPLACE PROCEDURE private.dispatch_drain_v1(p_batch integer DEFAULT 25, p_max_seconds integer DEFAULT 50)
 LANGUAGE plpgsql
AS $procedure$
declare started timestamptz := clock_timestamp(); res jsonb;
begin
  if not pg_catalog.pg_try_advisory_lock(pg_catalog.hashtextextended('uskoci:dispatch_drain',0)) then return; end if;
  loop
    res := private.dispatch_tick(p_batch, pg_catalog.clock_timestamp());
    commit;
    exit when coalesce((res->>'processed')::integer, 0) = 0
      or pg_catalog.clock_timestamp() - started > pg_catalog.make_interval(secs => p_max_seconds);
  end loop;
  perform pg_catalog.pg_advisory_unlock(pg_catalog.hashtextextended('uskoci:dispatch_drain',0));
end;
$procedure$;
REVOKE ALL ON PROCEDURE private.dispatch_drain_v1(integer, integer) FROM PUBLIC;
select cron.schedule('uskoci_dispatch_drain', '10 seconds', 'call private.dispatch_drain_v1()');
-- pg_cron writes one row per run; keep a week of them.
select cron.schedule('uskoci_cron_log_cleanup', '23 3 * * *', $c$delete from cron.job_run_details where end_time < now() - interval '7 days'$c$);
commit;
