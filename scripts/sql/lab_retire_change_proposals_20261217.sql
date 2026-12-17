-- LAB 17.12.2026 (owner, 16.12.2026 / V30): a Dogovor has no formal change proposals; details are agreed in messages.
-- The app no longer calls these commands; the server stops accepting them from clients. The functions and the
-- proposal table stay for now (history, export and account closure still read them); the initial PROD migration drops them.
begin;
revoke execute on function public.rpc_propose_agreement_change_v2(uuid, integer, jsonb, text, text) from public, anon, authenticated;
revoke execute on function public.rpc_respond_agreement_change(uuid, boolean) from public, anon, authenticated;
revoke execute on function public.rpc_withdraw_agreement_change(uuid) from public, anon, authenticated;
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
