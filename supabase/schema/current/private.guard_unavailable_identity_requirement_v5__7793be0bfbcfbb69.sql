CREATE OR REPLACE FUNCTION private.guard_unavailable_identity_requirement_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if new.verified_identity_required then
  if tg_op='INSERT' then raise exception 'IDENTITY_VERIFICATION_UNAVAILABLE' using errcode='22023';end if;
  if new.verified_identity_required is distinct from old.verified_identity_required
   or ((new.status in('DRAFT','PUBLISHED') or (new.status='SELECTION' and old.status<>'ACTIVE'))
    and (new.status is distinct from old.status or new.revision is distinct from old.revision))
  then raise exception 'IDENTITY_VERIFICATION_UNAVAILABLE' using errcode='22023';end if;
 end if;
 -- Existing ACTIVE→SELECTION cancellation is a safe exit, not new selection.
 return new;
end $function$
