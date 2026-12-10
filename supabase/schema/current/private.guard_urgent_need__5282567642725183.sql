CREATE OR REPLACE FUNCTION private.guard_urgent_need()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare token text := current_setting('uskoci.urgent_activation_need', true);
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if tg_op = 'INSERT' and new.urgent then
    raise exception using errcode='22023', message='URGENT_ACTIVATION_RPC_REQUIRED';
  end if;
  if tg_op = 'UPDATE' and not coalesce(old.urgent,false) and new.urgent then
    if token is distinct from new.id::text then
      raise exception using errcode='22023', message='URGENT_ACTIVATION_RPC_REQUIRED';
    end if;
    if new.urgent_activated_at is null or new.urgent_expires_at is null
       or new.urgent_expires_at <= new.urgent_activated_at
       or nullif(btrim(coalesce(new.urgent_policy_version,'')),'') is null then
      raise exception using errcode='22023', message='URGENT_ACTIVATION_METADATA_INVALID';
    end if;
  end if;
  return new;
end;
$function$
