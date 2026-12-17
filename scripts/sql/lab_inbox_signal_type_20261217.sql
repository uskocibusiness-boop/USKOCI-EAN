-- LAB 17.12.2026 (owner): the per-account "changed" hint names the kind of event (no private data), so the app re-reads
-- only the screens that event concerns, at once, and nothing on a visit when nothing changed.
begin;
create or replace function private.inbox_signal_v1()
 returns trigger language plpgsql security definer set search_path to '' as $function$
begin
  begin
    perform realtime.send(jsonb_build_object('type', new.event_type), 'changed', 'inbox:' || new.recipient_user_id::text, true);
  exception when others then
    null; -- A hint that cannot be sent is caught up on the next foreground read.
  end;
  return null;
end
$function$;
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
