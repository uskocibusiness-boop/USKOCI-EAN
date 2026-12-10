CREATE OR REPLACE PROCEDURE private.dispatch_drain_v1(IN p_batch integer DEFAULT 25, IN p_max_seconds integer DEFAULT 50)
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
$procedure$
