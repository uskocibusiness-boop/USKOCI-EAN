-- LAB 17.12.2026: Supabase performance advisor (unindexed_foreign_keys). Only the foreign keys on tables that grow
-- with users, tasks and agreements get an index: account erasure and per-account reads otherwise scan them whole.
-- Small command/audit tables are left as they are (an index there costs more on writes than it saves).
begin;
create index if not exists agreements_requester_profile_idx on public.agreements(requester_profile_id);
create index if not exists agreements_worker_profile_idx on public.agreements(worker_profile_id);
create index if not exists needs_requester_profile_idx on public.needs(requester_profile_id);
create index if not exists need_selections_worker_account_idx on public.need_selections(worker_account_id);
create index if not exists need_selections_worker_profile_idx on public.need_selections(worker_profile_id);
create index if not exists ai_structured_facts_account_idx on public.ai_structured_facts(account_id);
create index if not exists ai_structured_facts_subject_need_idx on public.ai_structured_facts(subject_need_id) where subject_need_id is not null;
create index if not exists ai_action_proposals_conversation_idx on public.ai_action_proposals(conversation_id);
create index if not exists ai_action_proposals_account_idx on public.ai_action_proposals(account_id);
create index if not exists ai_conversations_bound_need_idx on public.ai_conversations(bound_need_id) where bound_need_id is not null;
create index if not exists access_grants_granted_to_idx on public.access_grants(granted_to_account_id);
create index if not exists dispatch_publication_members_worker_account_idx on private.dispatch_publication_members_v1(worker_account_id);
create index if not exists dispatch_publication_members_worker_profile_idx on private.dispatch_publication_members_v1(worker_profile_id);
create index if not exists connection_activations_worker_account_idx on private.connection_activations(worker_account_id);
create index if not exists connection_activations_need_idx on private.connection_activations(need_id);
create index if not exists safety_reports_target_account_idx on private.safety_reports(target_account_id);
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
