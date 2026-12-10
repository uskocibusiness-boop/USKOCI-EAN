CREATE OR REPLACE FUNCTION private.invalidate_resolved_location_fact()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare f public.ai_structured_facts; country text; geo jsonb; address text; wanted jsonb;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.fact_key not in ('need.task_country_code','need.task_geography','need.exact_address') or new.superseded_at is not null then return new; end if;
  perform 1 from public.ai_conversations where id=new.conversation_id for update;
  select * into f from public.ai_structured_facts where conversation_id=new.conversation_id and fact_key='need.resolved_location' and superseded_at is null for update;
  if not found then return new; end if;
  select fact_value#>>'{}' into country from public.ai_structured_facts where conversation_id=new.conversation_id and fact_key='need.task_country_code' and superseded_at is null;
  select fact_value into geo from public.ai_structured_facts where conversation_id=new.conversation_id and fact_key='need.task_geography' and superseded_at is null;
  select fact_value#>>'{}' into address from public.ai_structured_facts where conversation_id=new.conversation_id and fact_key='need.exact_address' and superseded_at is null;
  begin wanted:=private.normalize_resolved_location(f.fact_value,country,geo,address);
  exception when sqlstate '22023' then wanted:=null; end;
  if wanted is null then update public.ai_structured_facts set superseded_at=statement_timestamp() where id=f.id; end if;
  return new;
end;
$function$
