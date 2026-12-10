CREATE OR REPLACE FUNCTION private.capture_case_media_trigger_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if tg_table_name='safety_reports' then perform private.capture_case_media_v5('SAFETY_REPORT',new.id,1,new.agreement_id,new.need_id,null);
 elsif tg_table_name='agreement_execution' then
  if new.problem_opened_at is not null and (tg_op='INSERT' or old.problem_opened_at is null) then perform private.capture_case_media_v5('AGREEMENT_PROBLEM',new.agreement_id,new.agreement_version,new.agreement_id,null,null);end if;
 elsif tg_table_name='retention_holds' then
  if new.active then perform private.capture_case_media_v5('RETENTION_HOLD',new.id,new.revision,null,null,new.account_id,new.conversation_id);end if;
 end if;return new;
end $function$
