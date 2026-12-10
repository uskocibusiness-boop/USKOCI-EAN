CREATE OR REPLACE FUNCTION private.safety_guard_interaction_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.agreements; other uuid;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if tg_table_name='marketplace_responses' then
  if new.status not in('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED') then return new; end if;
  select requester_account_id into other from public.needs where id=new.need_id;
  perform private.safety_assert_pair(new.worker_account_id,other);
 elsif tg_table_name='agreements' then
  perform private.safety_assert_pair(new.requester_account_id,new.worker_account_id);
 elsif tg_table_name='agreement_messages' then
  select * into a from public.agreements where id=new.agreement_id;
  perform private.safety_assert_pair(a.requester_account_id,a.worker_account_id);
 elsif tg_table_name='agreement_change_proposals' then
  if tg_op='UPDATE' and new.status<>'ACCEPTED' then return new; end if;
  select * into a from public.agreements where id=new.agreement_id;
  perform private.safety_assert_pair(a.requester_account_id,a.worker_account_id);
 elsif tg_table_name='access_grants' then
  if new.status<>'GRANTED' then return new; end if;
  perform private.safety_assert_pair(new.granted_by_account_id,new.granted_to_account_id);
 end if;
 return new;
end;
$function$
