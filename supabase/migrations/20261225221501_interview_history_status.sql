-- The owner's list needs only the current status. Do not fetch a whole
-- transcript per row or expose turn identifiers, locations or attachments.
create or replace function private.read_drafts(actor uuid, op text, body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare v jsonb;
begin
  if op='drafts.get' then
    v:=private.draft_view(actor,(body->>'id')::uuid);
    if v is null then perform private.fail('UNAVAILABLE'); end if;
    return v;
  elsif op='drafts.list' then
    return coalesce((
      select jsonb_agg(jsonb_build_object('id',d.id,'role',d.kind,'market',d.market,'stage',d.stage,
        'baseProfileVersion',d.base_profile_version,'title',coalesce(d.facts->>'title',d.facts#>>'{services,0,label}',
          (select left(t.question,100) from private.turns t where t.draft_id=d.id
            order by t.started_at,t.version,(t.state='FAILED') desc,t.request_id limit 1)),
        'historyStatus',case
          when d.stage not in ('EMPTY','ASK','READY') then null
          when latest.state='FAILED' or (latest.state in ('STARTED','SENT')
            and latest.started_at<=now()-interval '90 seconds') then 'FAILED'
          when latest.state in ('STARTED','SENT') then 'PENDING'
          -- Matches mapFollowupFailed in initial_draft_view. mapNext alone
          -- proves neither a failed follow-up nor consent to request one.
          when latest.followup_failed and d.kind='NEED' and d.stage='ASK' and latest.version=d.version-2
            and d.facts#>>'{mapNext,turnId}'=latest.request_id::text and not (d.facts?'afterMap')
            and d.points<>'[]'::jsonb and latest.state='DONE' then 'NO_REPLY'
          when d.kind='WORKER' and d.base_profile_version is distinct from coalesce((
            select w.version from private.work_profiles w where w.user_id=actor),0) then null
          when d.stage='READY' and d.missing<>'[]'::jsonb then null
          when d.points='[]'::jsonb and d.facts @> '{"services":[{"modes":["ON_SITE"]}]}'
            and ((d.kind='NEED' and d.facts#>>'{locations,0}' is not null and not (d.missing?'locations')
              and (d.stage='READY' or (d.stage='ASK' and (d.missing?'pin' or d.facts?'mapNext')
                and not (d.missing?'address') and not (d.facts @> '{"awaitingAddress":true}')
                and not coalesce((d.facts#>'{mapRequest,suggestions}') ?| array['missing','several'],false))))
            or (d.kind='WORKER' and d.stage='READY' and d.facts#>>'{areas,0}' is not null
              and d.facts#>>'{territoryIds,0}' is null)) then 'POINTS'
          when d.stage='READY' then 'READY'
        end,
        'version',d.version,'updatedAt',d.updated_at,'resultId',d.result_id) order by d.updated_at desc,d.id desc)
      from (select * from private.drafts where owner_id=actor and stage<>'DELETED'
        and (body->>'role' is null or kind=body->>'role')
        and (not coalesce((body->>'open')::boolean,false) or stage<>'PUBLISHED')
        and (body->>'before' is null or (updated_at,id)<((body->>'before')::timestamptz,
            coalesce((body->>'beforeId')::uuid,'00000000-0000-0000-0000-000000000000')))
        order by updated_at desc,id desc limit 50) d
      left join lateral (
        select t.state,t.started_at,t.version,t.request_id,
          (t.map_followup->>'state'='FAILED' and t.provider_reply and t.after_map_reply is null) as followup_failed
        from private.turns t where t.draft_id=d.id and t.owner_id=actor
        order by t.started_at desc,t.version desc,(t.state='FAILED'),t.request_id desc limit 1
      ) latest on true
    ),'[]'::jsonb);
  elsif op='drafts.turn' then
    select jsonb_build_object('id',t.draft_id,'state',case when t.state in ('STARTED','SENT')
      and t.started_at<=now()-interval '90 seconds' then 'FAILED' else t.state end)
      into v from private.turns t where t.owner_id=actor and t.request_id=(body->>'requestId')::uuid;
    return coalesce(v,'{"state":"UNKNOWN"}'::jsonb);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;
