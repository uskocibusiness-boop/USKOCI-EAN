-- STATUS: APPLIED on DEV 2026-12-05 inside r10_reseal_package_20261205.sql (ledger 425->426, migration 20261205212447).
-- R10-sealed (closure_source_digest_v5, closure_erasure_program_digest_v5, closure_schema_digest_v5_139); not PROD.
-- Expected post md5 50f9fb2c612470a01c2ae46928bccfc4
-- WI-33 / F-360: two BEFORE INSERT triggers on notification_deliveries both suppress. pre_v3_closure_delivery fires first
-- (name order) and writes ACCOUNT_CLOSING; pre_v3_safety_delivery then overwrote it with ACCOUNT_BLOCKED, so a closing
-- account's delivery recorded the wrong reason. The state (SUPPRESSED) was right either way. The safety guard now keeps an
-- ACCOUNT_CLOSING reason; every other case is unchanged (it still suppresses and still outranks a preference reason).
DO $preflight$ BEGIN
  IF md5(pg_get_functiondef('private.safety_guard_delivery()'::regprocedure)) <> 'e4de630880bc9b21e13e3ee8209d15fb'
  THEN RAISE EXCEPTION 'F360_SAFETY_DELIVERY_PREIMAGE_DRIFT'; END IF;
END $preflight$;
CREATE OR REPLACE FUNCTION private.safety_guard_delivery()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e public.user_activity_events;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 select * into e from public.user_activity_events where id=new.event_id;
 if found and new.suppression_reason is distinct from 'ACCOUNT_CLOSING' and private.safety_event_blocked(e) then new.state:='SUPPRESSED';new.suppression_reason:='ACCOUNT_BLOCKED';end if;
 return new;
end;
$function$
;
