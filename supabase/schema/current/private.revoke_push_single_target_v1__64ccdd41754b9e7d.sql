CREATE OR REPLACE FUNCTION private.revoke_push_single_target_v1(p_admission_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.notification_push_attempts%rowtype;
begin
 if current_user<>'postgres' then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 if not pg_try_advisory_xact_lock(hashtextextended('uskoci:push-claim',0)) then return false; end if;
 perform 1 from public.notification_deliveries d join public.notification_push_attempts x on x.delivery_id=d.id
  where x.id=p_admission_id and x.single_target_admission is not null for update of d;
 select * into a from public.notification_push_attempts where id=p_admission_id for update;
 if not found or a.single_target_admission is null then return false; end if;
 -- A started/uncertain provider call cannot be cancelled or re-authorized. Preserve its evidence.
 if a.transport_state not in ('PENDING','SEND_LEASED') or a.send_count<>0 then return false; end if;
 update public.notification_push_attempts set transport_state='SUPPRESSED',outcome='FATAL',error_code='ADMISSION_REVOKED',
  single_target_claimed_at=coalesce(single_target_claimed_at,clock_timestamp()),lease_id=null,lease_until=null,next_attempt_at=null where id=a.id;
 return true;
end $function$
