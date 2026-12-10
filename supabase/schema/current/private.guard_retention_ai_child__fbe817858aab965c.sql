CREATE OR REPLACE FUNCTION private.guard_retention_ai_child()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare parent_id uuid; old_id uuid; evidence boolean;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 parent_id:=case when tg_op='DELETE' then old.conversation_id else new.conversation_id end;
 old_id:=case when tg_op='UPDATE' then old.conversation_id else parent_id end;
 perform 1 from public.ai_conversations where id in(parent_id,old_id) order by id for update;
 if tg_op<>'DELETE' then
   evidence:=tg_table_name<>'ai_messages';
   if tg_table_name='ai_messages' then evidence:=cardinality(new.proposed_fact_ids)>0 or new.safety in('REVIEW','BLOCK'); end if;
   update public.ai_conversations set retention_unbound_origin=false where id=parent_id and retention_unbound_origin
    and (coalesce(evidence,false) or status='ABANDONED');
 end if;
 if tg_op='DELETE' then return old; end if;return new;
end $function$
