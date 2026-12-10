CREATE OR REPLACE FUNCTION private.after_need_revision()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r record;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if new.revision>old.revision then
  for r in with affected as (
   update public.marketplace_responses set status='STALE_REVIEW_REQUIRED'
    where need_id=new.id and submitted_against_need_revision=old.revision
     and status in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED')
    returning id,worker_account_id,current_version)
   select distinct on(worker_account_id) * from affected order by worker_account_id,id
  loop
   -- Own Application is the safe target even while the revised Need is DRAFT.
   perform private.emit_event(r.worker_account_id,'WORKER','NEED_REVISED','RESPONSE',r.id,new.revision,
    'Zadatak je izmenjen','Pregledajte svoju prijavu pre nastavka.',
    'need-revised:'||new.id::text||':'||new.revision::text||':worker:'||r.worker_account_id::text,
    'NORMAL',jsonb_build_object('needId',new.id,'responseId',r.id,'fromRevision',old.revision,'needRevision',new.revision),null);
  end loop;
  update public.opportunity_deliveries set status='EXPIRED'
   where need_id=new.id and need_revision=old.revision and status in('READY','SEEN');
  update public.dispatch_rounds set status='STOPPED',stop_reason='NEED_REVISED'
   where need_id=new.id and need_revision=old.revision and status in('PLANNED','SENT');
  -- Never dispatch or auto-publish a newly revised DRAFT.
 end if;
 return new;
end;
$function$
