-- A catalogue refresh can resolve an ID without changing the reviewed offer.
-- A different service or branch needs a new, explicit approval of the draft.
-- Retain the same locks, metering, mode checks and grants as the previous writer.
create or replace function gateway.service_review_step(actor uuid, session_key uuid, step text, args jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  d private.drafts;
  draft_key uuid:=(args->>'draftId')::uuid;
  rid uuid:=(args->>'requestId')::uuid;
  expected integer:=(args->>'version')::integer;
  current_revision bigint;
  tree jsonb;
  claim uuid;
  tag jsonb:=jsonb_build_object('requestId',rid,'version',expected);
  bill private.model_usage;
  metered jsonb;
  tokens integer;
  old_row jsonb;
  new_row jsonb;
  proposed jsonb;
  pos integer;
  review_again boolean:=false;
begin
  if actor is null or session_key is null or rid is null or draft_key is null or
    auth.jwt()->>'role' is distinct from 'service_role' or not exists (
      select from auth.sessions s join auth.users u on u.id=s.user_id
      where s.id=session_key and s.user_id=actor and (s.not_after is null or s.not_after>now())
        and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null
        and (u.banned_until is null or u.banned_until<=now())
    ) then perform private.fail('SESSION_EXPIRED'); end if;
  if expected is null or expected<1 or step is null or step not in ('service.read','service.reserve','service.finish')
    then perform private.fail('INVALID_INPUT'); end if;
  perform private.check_account(actor);
  d:=private.lock_draft(actor,draft_key,expected);
  if d.stage<>'READY' then perform private.fail('NOT_READY'); end if;
  if step='service.finish' then
    claim:=(args->>'claim')::uuid;
    if claim is null or d.service_claim is distinct from (tag||jsonb_build_object(
         'claim',claim,'catalogVersion',args->'catalogVersion'))
      then perform private.fail('STALE'); end if;
    select * into strict bill from private.model_usage u where u.user_id=actor and u.request_id=claim for update;
    metered:=private.interview_metering(args->'usage');
    tokens:=(metered->>'totalTokenCount')::integer;
    -- A missing response is charged at its reservation. Never install any
    -- part of an unmetered answer or of one from a disabled model.
    update private.drafts set service_claim=tag||'{"state":"FAILED"}'::jsonb where id=draft_key;
    if metered is null or tokens>bill.reserved then return '{"state":"FAILED"}'::jsonb; end if;
    update private.model_usage set charged=tokens,metering=metered where user_id=actor and request_id=claim;
    if not exists(select from private.model_limits where singleton and enabled and model=bill.model)
      then return '{"state":"FAILED"}'::jsonb; end if;
    if args->>'state'='CLARIFY' then
      update private.drafts set service_claim=tag||'{"state":"CLARIFY"}'::jsonb where id=draft_key;
      return '{"state":"CLARIFY"}'::jsonb;
    end if;
    proposed:=args->'services';
    if args->>'state' is distinct from 'CURRENT' or jsonb_typeof(proposed) is distinct from 'array'
      or jsonb_array_length(proposed)<>jsonb_array_length(d.facts->'services')
      then return '{"state":"FAILED"}'::jsonb; end if;
    current_revision:=(args->>'catalogVersion')::bigint;
    if current_revision is null or current_revision<>(select version from private.catalog_state where singleton)
      then return '{"state":"RETRY"}'::jsonb; end if;
    for pos in 0..jsonb_array_length(proposed)-1 loop
      old_row:=d.facts->'services'->pos;
      new_row:=proposed->pos;
      -- Only the identity of a stale proposal may vary. The consent, the
      -- handoff, modes and every already resolved ID remain authoritative.
      if new_row=old_row and not private.unresolved_service(old_row,current_revision) then continue; end if;
      if not private.unresolved_service(old_row,current_revision) or jsonb_typeof(new_row) is distinct from 'object'
        or (new_row-array['id','label','parentId','path','proposedAt']) is distinct from
           (old_row-array['id','label','parentId','path','proposedAt'])
        or (new_row->>'id' is null and (new_row->'proposedAt' is distinct from to_jsonb(current_revision)
            or jsonb_typeof(new_row->'path') is distinct from 'array' or new_row->>'parentId' is null))
        or (new_row->>'id' is not null and (new_row ?| array['path','parentId','proposedAt'] or not exists(
          select from private.services s where s.id=(new_row->>'id')::uuid
            and s.kind='SERVICE' and s.label=new_row->>'label')))
        then return '{"state":"FAILED"}'::jsonb; end if;
      -- Ignore IDs and the snapshot stamp. A registered prefix may now
      -- be represented by one ID, so compare the path from the old anchor.
      if not review_again and (old_row->>'label' is distinct from new_row->>'label' or not exists (
        with recursive route(id,labels) as (
          select coalesce(new_row->>'id',new_row->>'parentId')::uuid,
                 array(select x->>'label' from jsonb_array_elements(new_row->'path') x)
          union all
          select s.parent_id,array_prepend(s.label,r.labels)
          from route r join private.services s on s.id=r.id
          where cardinality(r.labels)<jsonb_array_length(old_row->'path')
        )
        select from route where id=(old_row->>'parentId')::uuid
          and labels=array(select x->>'label' from jsonb_array_elements(old_row->'path') x)
      )) then review_again:=true; end if;
    end loop;
    update private.drafts set service_claim=null, facts=jsonb_set(facts,'{services}',proposed),
      version=version+case when review_again then 1 else 0 end,
      updated_at=case when review_again then now() else updated_at end where id=draft_key;
    -- Return a state, never raise here: the replacement and its receipt must commit.
    if review_again then return '{"state":"STALE"}'::jsonb; end if;
    return '{"state":"CURRENT"}'::jsonb;
  end if;

  -- A profile may change after the first refusal, for example while the
  -- user is deciding on a review. Never block settlement of a reserved call.
  -- The draft is already locked, so do not acquire a profile row lock here.
  if d.kind='WORKER' and d.base_profile_version is distinct from
     coalesce((select w.version from private.work_profiles w where w.user_id=actor),0)
    then perform private.fail('PROFILE_CHANGED'); end if;

  select c.version,case when step='service.read' and c.version is distinct from (args->>'catalogVersion')::bigint
    then c.snapshot end into strict current_revision,tree from private.catalog_state c where c.singleton;
  select jsonb_agg(n-1 order by n) into proposed from jsonb_array_elements(d.facts->'services')
    with ordinality as s(row_data,n) where private.unresolved_service(row_data,current_revision);
  if proposed is null then return '{"state":"CURRENT"}'::jsonb; end if;
  -- A lost acknowledgement, even of an inconclusive review, must not
  -- purchase a second generation for the same confirmation.
  if d.service_claim @> tag and d.service_claim?'state' then
    return jsonb_build_object('state',d.service_claim->>'state');
  end if;
  if step='service.read' then
    if d.kind='NEED' then perform private.check_review_deadline(d.facts); end if;
    perform private.throttle(actor,'interview',60,60);
    return jsonb_build_object('state','REVIEW','catalog',tree,'services',d.facts->'services',
      'pending',proposed,'excludedServiceIds',coalesce(d.facts->'excludedServiceIds','[]'::jsonb),
      'role',d.kind,'catalogVersion',current_revision);
  end if;

  if (args->>'catalogVersion')::bigint is distinct from current_revision
    then return '{"state":"RETRY"}'::jsonb; end if;
  if d.service_claim?'claim' and (d.service_claim @> tag or exists(select from private.model_usage u
      where u.user_id=actor and u.request_id=(d.service_claim->>'claim')::uuid and u.started_at>clock_timestamp()-interval '60 seconds'))
    then perform private.fail('TURN_IN_PROGRESS'); end if;
  tokens:=(args->>'reserve')::integer;
  if not private.can_reserve_model(actor,'interview',args->>'model',tokens)
    then return '{"state":"DENIED"}'::jsonb; end if;
  -- A capped budget may have waited on another reservation. Recheck
  -- at the write boundary, after replay and existing claim handling.
  if d.kind='NEED' then perform private.check_review_deadline(d.facts); end if;
  claim:=gen_random_uuid();
  insert into private.model_usage(user_id,request_id,model,reserved,charged)
    values(actor,claim,args->>'model',tokens,tokens);
  update private.drafts set service_claim=tag||jsonb_build_object('claim',claim,'catalogVersion',current_revision)
    where id=draft_key;
  return jsonb_build_object('state','RESERVED','claim',claim);
end $$;
revoke all on function gateway.service_review_step(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function gateway.service_review_step(uuid,uuid,text,jsonb) to service_role;
