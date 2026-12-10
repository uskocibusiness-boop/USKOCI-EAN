CREATE OR REPLACE FUNCTION private.guard_requester_identity_writer()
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

 if new.kind='REQUESTER' and auth.role()='authenticated'
   and new.display_name is distinct from old.display_name
   and nullif(current_setting('uskoci.profile_mutation',true),'') is distinct from 'REQUESTER_IDENTITY' then
   raise exception 'REQUESTER_PROFILE_REQUIRES_AUTHORITY' using errcode='42501'; end if;
 return new;
end;
$function$
