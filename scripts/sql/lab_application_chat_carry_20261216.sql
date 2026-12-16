-- LAB 16.12.2026 (owner): messages written before a Dogovor continue in that person's private Dogovor thread.
-- When an agreement is created from a response, the response's messages are copied (same sender, time and read
-- state) into agreement_messages, ahead of anything written in the Dogovor. The pre-agreement chat itself is
-- then read-only (CHAT_MOVED_TO_AGREEMENT). Group threads are not touched: these messages were private.
begin;
create or replace function private.agreement_carry_application_messages_v1()
 returns trigger language plpgsql security definer set search_path to 'pg_catalog' as $$
begin
  if new.selected_response_id is null then return new; end if;
  insert into public.agreement_messages(agreement_id, agreement_version, sender_account_id, body, created_at, read_at, client_message_id, photo_asset_ids)
  select new.id, coalesce(new.current_version, 1), m.sender_account_id, m.body, m.created_at, m.read_at, 'app:' || m.id::text, '{}'::uuid[]
    from public.application_messages m
   where m.response_id = new.selected_response_id
     and m.sender_account_id in (new.requester_account_id, new.worker_account_id)
   order by m.created_at
  on conflict do nothing;
  return new;
end $$;
revoke all on function private.agreement_carry_application_messages_v1() from public, anon, authenticated;
drop trigger if exists agreement_carry_application_messages on public.agreements;
create trigger agreement_carry_application_messages after insert on public.agreements
  for each row execute function private.agreement_carry_application_messages_v1();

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
