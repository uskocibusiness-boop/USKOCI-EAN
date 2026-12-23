create or replace function private.guard_proposals(actor uuid, op text, body jsonb)
returns void language plpgsql volatile set search_path = '' as $$
declare
  d private.drafts;
  draft_key uuid:=(body->>'draftId')::uuid;
  revision bigint;
  owner_market text;
  current_profile integer;
  failed uuid;
begin
  if op='work.accept' then
    -- Same lock order as write_work_profile.
    select a.market into owner_market from private.accounts a where a.id=actor for update;
    select w.version into current_profile from private.work_profiles w where w.user_id=actor for update;
  end if;
  d:=private.lock_draft(actor,draft_key,(body->>'version')::int);
  -- The writer already uses these locks. Check the latest turn under
  -- the same lock, including a timed-out turn finalized by lock_draft.
  if d.stage<>'READY' then return; end if;
  -- Match the owner's transcript order. Updating photos or a pin can
  -- advance the version but cannot answer an outstanding message.
  select case when t.state='FAILED' then t.request_id end into failed from private.turns t
    where t.draft_id=d.id and t.owner_id=actor
    order by t.started_at desc,t.request_id desc limit 1;
  if failed is not null and body->>'keepAfter' is distinct from failed::text then
    perform private.fail('STALE');
  end if;
  -- As before, only unpublished services need a catalogue lock.
  if not (d.facts @? '$.services[*] ? (@.id == null || !exists(@.id))') then return; end if;
  if op='work.accept' then
    -- Let the normal writer reject an inapplicable draft. The stored base
    -- cannot be replaced by a client supplying the newest profile version.
    if d.kind<>'WORKER' or d.stage<>'READY' or d.market is distinct from owner_market then return; end if;
    if d.base_profile_version is distinct from coalesce(current_profile,0)
      then perform private.fail('PROFILE_CHANGED'); end if;
    if d.base_profile_version is distinct from (body->>'profileVersion')::integer
      then perform private.fail('STALE'); end if;
  end if;
  select version into strict revision from private.catalog_state where singleton for update;
  if exists(select from jsonb_array_elements(d.facts->'services') svc
      where private.unresolved_service(svc,revision))
  then
    if op='tasks.publish' and d.kind='NEED' then perform private.check_review_deadline(d.facts); end if;
    perform private.fail('SERVICE_REFRESH');
  end if;
end $$;
revoke all on function private.guard_proposals(uuid,text,jsonb) from public,anon,authenticated,service_role;
