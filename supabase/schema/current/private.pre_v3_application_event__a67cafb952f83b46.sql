CREATE OR REPLACE FUNCTION private.pre_v3_application_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.marketplace_responses; owner_id uuid; previous_hash text; kind text;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 select * into r from public.marketplace_responses where id=new.response_id;
 if not found or r.current_version<>new.version then raise exception 'APPLICATION_EVENT_VERSION_MISMATCH'; end if;
 select requester_account_id into owner_id from public.needs where id=r.need_id;
 if owner_id is null then raise exception 'APPLICATION_EVENT_OWNER_MISSING'; end if;
 if new.version=1 then kind:='RESPONSE_RECEIVED';
 else
  select content_hash into previous_hash from public.marketplace_response_versions
   where response_id=new.response_id and version=new.version-1;
  if not found then raise exception 'APPLICATION_EVENT_PREDECESSOR_MISSING'; end if;
  -- A different request ID with identical persisted semantics is not an update notification.
  if previous_hash is not distinct from new.content_hash then return new; end if;
  kind:='RESPONSE_UPDATED';
 end if;
 perform private.emit_event(owner_id,'REQUESTER',kind,'RESPONSE',r.id,new.version,
  case when kind='RESPONSE_RECEIVED' then 'Nova prijava' else 'Prijava je izmenjena' end,
  case when kind='RESPONSE_RECEIVED' then 'Imate novu prijavu za Zadatak.' else 'Pregledajte aktuelne uslove prijave.' end,
  case when kind='RESPONSE_RECEIVED' then 'response-received:' else 'response-updated:' end||r.id::text||':'||new.version::text,
  'NORMAL',jsonb_build_object('needId',r.need_id,'responseId',r.id,'responseVersion',new.version),null);
 return new;
end;
$function$
