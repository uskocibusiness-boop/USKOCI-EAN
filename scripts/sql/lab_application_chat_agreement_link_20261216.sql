-- LAB 16.12.2026: the application conversation names its Dogovor once one exists, so the app opens the Dogovor thread
-- (where these messages continue) instead of a read-only copy. It also names the task and the other person for the header.
begin;
create or replace function public.rpc_list_application_messages_v1(p_response_id uuid)
returns jsonb language plpgsql security definer set search_path to 'pg_catalog' as $$
declare v_uid uuid := auth.uid(); c record; v_rows jsonb;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  select * into c from private.application_chat_parties(p_response_id);
  if not found or v_uid not in (c.requester, c.worker) then raise exception 'NOT_PARTY' using errcode = '42501'; end if;
  update public.application_messages set read_at = statement_timestamp()
   where response_id = p_response_id and sender_account_id <> v_uid and read_at is null;
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'mine', m.sender_account_id = v_uid, 'body', m.body,
    'createdAt', m.created_at, 'read', m.read_at is not null) order by m.created_at, m.id), '[]'::jsonb)
    into v_rows from (select * from public.application_messages where response_id = p_response_id order by created_at desc, id desc limit 200) m;
  return jsonb_build_object('responseId', p_response_id, 'needId', c.need_id, 'role', case when v_uid = c.requester then 'REQUESTER' else 'WORKER' end,
    'open', c.response_status not in ('WITHDRAWN', 'NOT_SELECTED', 'EXPIRED', 'STALE', 'SELECTED') and c.need_status in ('PUBLISHED', 'SELECTION')
      and not private.safety_pair_blocked(c.requester, c.worker),
    'moved', c.response_status = 'SELECTED',
    'agreementId', (select g.id from public.agreements g where g.selected_response_id = p_response_id order by g.created_at desc limit 1),
    'taskTitle', (select n.title from public.needs n where n.id = c.need_id),
    'otherName', (select p.display_name from public.app_profiles p
      where p.account_id = case when v_uid = c.requester then c.worker else c.requester end
        and p.kind = case when v_uid = c.requester then 'WORKER' else 'REQUESTER' end),
    'canWrite', v_uid = c.requester or exists (select 1 from public.application_messages m where m.response_id = p_response_id and m.sender_account_id = c.requester),
    'messages', v_rows);
end $$;

-- Closure and retention re-bound to the new source digest (the function set changed).
do $rebind$
declare def text; old_digest text; new_digest text := private.closure_source_digest_v5();
begin
  def := pg_get_functiondef('private.retention_ai_source_ready()'::regprocedure);
  old_digest := substring(def from 'closure_source_digest_v5\(\)=''([0-9a-f]{64})''');
  if old_digest is null then raise exception 'DIGEST_LITERAL_NOT_FOUND'; end if;
  if old_digest <> new_digest then execute replace(def, old_digest, new_digest); end if;
end $rebind$;
update private.closure_erasure_source_v5 set sha256 = private.closure_source_digest_v5() where singleton;
update private.closure_source_v5 set sha256 = private.closure_source_digest_v5() where singleton;
commit;
