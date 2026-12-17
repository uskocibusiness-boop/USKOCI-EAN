-- LAB 17.12.2026 (owner, V30): Dogovor has no formal change proposals. The three proposal commands are dropped.
-- The closure digests list the propose command among the functions they hash; that entry is taken out of both
-- digest functions first (the source digest's own count goes from 312 to 311), then the commands are dropped and the closure readiness is bound to the new digest.
-- The proposal table and its readers stay until the initial PROD migration (history, export, closure).
begin;
do $digests$
declare fn text; def text; entry constant text := '''public.rpc_propose_agreement_change_v2(uuid,integer,jsonb,text,text)'',';
begin
  foreach fn in array array['private.closure_source_digest_v5()', 'private.closure_erasure_program_digest_v5()'] loop
    def := pg_get_functiondef(fn::regprocedure);
    if position(entry in def) = 0 then raise exception 'DIGEST_ENTRY_NOT_FOUND %', fn; end if;
    def := replace(def, entry, '');
    if fn = 'private.closure_source_digest_v5()' then
      if position('having count(*)=312' in def) = 0 then raise exception 'DIGEST_COUNT_NOT_FOUND'; end if;
      def := replace(def, 'having count(*)=312', 'having count(*)=311');
    end if;
    execute def;
  end loop;
end $digests$;
drop function public.rpc_propose_agreement_change_v2(uuid, integer, jsonb, text, text);
drop function public.rpc_respond_agreement_change(uuid, boolean);
drop function public.rpc_withdraw_agreement_change(uuid);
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
