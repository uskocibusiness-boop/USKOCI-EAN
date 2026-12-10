-- WI-39 (owner, 06.12.2026: "spisak obaveštenja treba da se osveži sam kad stigne novo, bez stalnog proveravanja").
-- A new row in public.user_activity_events sends one empty private Broadcast "changed" on topic 'inbox:<recipient>'.
-- The wire carries no event, title, count or role: it is only a hint; the app re-reads its own inbox through the
-- existing RPC. Only the recipient may join that topic (RLS on realtime.messages). Supabase keeps broadcast rows
-- in realtime.messages for 3 days. A failed send never fails the event write.
-- R10: no sealed body changes; the new trigger moves closure_schema_digest_v5_139 (record the new baseline).
-- STATUS: APPLIED on DEV 2026-12-06 (ledger 430->431, migration 20261206093322); rolled-back readback sent=1 (payload keys: id).
do $pre$
begin
  if private.data_export_policy_binding() is not null or private.closure_binding_v5() is not null
  or private.closure_erasure_binding_v5() is not null or private.retention_execution_binding() is not null
  or private.retention_ai_source_ready() then raise exception 'WI39_PREFLIGHT_GATES_OPEN'; end if;
  if to_regprocedure('private.inbox_signal_v1()') is not null
  or exists(select 1 from pg_trigger where tgrelid='public.user_activity_events'::regclass and not tgisinternal)
  or exists(select 1 from pg_policy where polrelid='realtime.messages'::regclass)
  then raise exception 'WI39_PREFLIGHT_UNEXPECTED_STATE'; end if;
  if to_regprocedure('realtime.send(jsonb,text,text,boolean)') is null then raise exception 'WI39_PREFLIGHT_NO_REALTIME_SEND'; end if;
end $pre$;

create function private.inbox_signal_v1() returns trigger
language plpgsql security definer set search_path = '' as $function$
begin
  begin
    perform realtime.send('{}'::jsonb, 'changed', 'inbox:' || new.recipient_user_id::text, true);
  exception when others then
    null; -- A hint that cannot be sent is caught up on the next focus or foreground read.
  end;
  return null;
end
$function$;
revoke all on function private.inbox_signal_v1() from public, anon, authenticated;

create trigger user_activity_events_inbox_signal_v1 after insert on public.user_activity_events
  for each row execute function private.inbox_signal_v1();

create policy inbox_signal_read_v1 on realtime.messages for select to authenticated
  using (realtime.messages.extension = 'broadcast' and (select realtime.topic()) = 'inbox:' || (select auth.uid())::text);

do $post$
begin
  if not exists(select 1 from pg_trigger where tgrelid='public.user_activity_events'::regclass and tgname='user_activity_events_inbox_signal_v1')
  or (select count(*) from pg_policy where polrelid='realtime.messages'::regclass) <> 1
  or has_function_privilege('authenticated','private.inbox_signal_v1()','execute')
  or private.retention_ai_source_ready() then raise exception 'WI39_POSTFLIGHT_MISMATCH'; end if;
end $post$;
