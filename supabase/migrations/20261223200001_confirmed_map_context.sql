-- A map anchor can represent the entire municipality. A resolved
-- settlement has its own public name in the same territorial registry.
-- A manual point already supplies the settlement separately as its area.
create function private.confirmed_interview_name(pin jsonb,anchor_name text)
returns text language sql stable strict set search_path='' as $$
  select coalesce((select regexp_replace(t.name,' [(][^()]+[)]$','')
    from private.territories t where t.id=pin->>'territoryId' and t.kind='PLACE' and t.market='RS'
      and pin->>'resolutionId' is not null), anchor_name)
$$;
revoke all on function private.confirmed_interview_name(jsonb,text) from public,anon,authenticated,service_role;

create or replace function gateway.interview_with_localities(actor uuid,session_key uuid,args jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb; labels jsonb;
begin
  -- The original begin locks exactly this owner's revision, checks the
  -- session and authorizes a new turn. A replay must never gain context.
  result:=gateway.focused_interview_step(actor,session_key,'begin',args);
  if result->>'state' is distinct from 'ACQUIRED' or result->>'role' is distinct from 'NEED'
     or result->>'market' is distinct from 'RS' or jsonb_typeof(result#>'{facts,locations}') is distinct from 'array'
    then return result; end if;

  -- Hints can carry an unchanged, already confirmed stop while a different
  -- stop waits for confirmation. Never use the provider's label, city, area,
  -- personal note or any submitted string as a public name.
  select jsonb_agg(private.confirmed_interview_name(x.pin,p.name) order by x.n) into labels
    from private.drafts d
    cross join lateral jsonb_array_elements(case when d.points='[]' then d.point_hints else d.points end)
      with ordinality x(pin,n)
    left join private.places p on p.id=x.pin->>'placeId' and p.market=d.market and x.pin->'confirmed'='true'::jsonb
    where d.id=(result->>'id')::uuid and d.owner_id=actor and d.market='RS' and d.kind='NEED'
      and d.version=(args->>'version')::int
    having count(p.name)>0 and count(*)=jsonb_array_length(result#>'{facts,locations}');
  if labels is not null and labels is distinct from result#>'{facts,locations}' then
    result:=result||jsonb_build_object('confirmedLocalities',labels);
  end if;
  return result;
end $$;
revoke all on function gateway.interview_with_localities(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function gateway.interview_with_localities(uuid,uuid,jsonb) to service_role;

-- Only the server asks for the full interview context. An old Edge asking
-- for the short map prompt keeps exactly its original response and cost.
create function gateway.confirmed_map_context(actor uuid,session_key uuid,args jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  result jsonb:=gateway.map_followup_step(actor,session_key,'map.begin',args);
  d private.drafts;
  plan jsonb;
  route jsonb;
  areas jsonb;
  history jsonb;
  snapshot jsonb;
  scope text;
  known jsonb;
begin
  -- Receipt, active turn, session, actor, expected revision, complete route
  -- and pending grants are checked under this same lock by map_followup_step.
  if result->>'state' is distinct from 'ACQUIRED' then return result; end if;
  select * into strict d from private.drafts
    where id=(args->>'draftId')::uuid and owner_id=actor and version=(args->>'version')::int
      and kind='NEED' and market='RS' and stage='ASK';

  -- Same ordered public registry names as interview_with_localities. A
  -- district may only come from the verified/public part of a saved point.
  select jsonb_agg(private.confirmed_interview_name(x.pin,p.name) order by x.n),jsonb_agg(case
      when x.pin ?| array['resolutionId','manualTerritoryId']
        and char_length(x.pin->>'area') between 1 and 100
        and private.service_key(x.pin->>'area') is distinct from private.service_key(x.pin->>'privateLabel')
        and private.public_text_reason(x.pin->>'area','TASK') is null
        then x.pin->>'area' end order by x.n)
    into route,areas
    from jsonb_array_elements(d.points) with ordinality x(pin,n)
    join private.places p on p.id=x.pin->>'placeId' and p.market=d.market and x.pin->'confirmed'='true';
  if jsonb_array_length(route) is distinct from jsonb_array_length(d.points) then return '{"state":"SKIP"}'; end if;

  -- No location opt-in on this action. Use the same history contract as
  -- interview.begin(false), including the whole-pair suffix and after-map
  -- answers. Edge still scrubs ordinary messages before model transport.
  select coalesce(jsonb_agg(jsonb_build_array(
    jsonb_build_object('role','user','text',case when q.map_lookup then '' else q.question end),
    case when q.map_lookup then '{"role":"assistant","text":"","privateMap":true}'::jsonb
      else jsonb_build_object('role','assistant','text',concat_ws(E'\n',q.answer,q.after_map_reply)) end
    ) order by q.started_at,q.version),'[]') into history
    from (select t.started_at,t.version,t.question,t.answer,t.after_map_reply,t.map_lookup,
      sum(case when t.map_lookup then 0 else octet_length(t.question)+octet_length(t.answer)
        +coalesce(octet_length(t.after_map_reply),0) end)
        over(order by t.started_at desc,t.version desc rows unbounded preceding) as history_bytes
      from private.turns t where t.owner_id=actor and t.draft_id=d.id and t.state='DONE'
        and t.provider_reply and t.version<=d.version-2) q
    where q.history_bytes<=42000;

  known:=result->'known';
  scope:=d.facts->>'scope';
  if jsonb_typeof(d.facts->'scope')='string' and char_length(scope) between 2 and 4000
    and private.public_text_reason(scope,'TASK') is null
    and private.service_key(scope) !~ '\y(?:pin|sifr\w*|lozink\w*|passcode|ulazni kod|kod (?:je |glasi )?[0-9]+|kod za (?:interfon|lift|kapiju))\y'
    then known:=known||jsonb_build_object('scope',scope); end if;

  -- Only the selected service, never a whole arbitrary facts object. The
  -- server converts its catalogue ID(s) to model references. A new service
  -- keeps its proposed parent and path, not any private provider metadata.
  plan:=d.facts#>'{services,0}';
  plan:=jsonb_build_object('id',plan->'id','label',known->'service','modes',plan->'modes')
    || case when plan->>'id' is null and jsonb_typeof(plan->'path')='array' then
      jsonb_strip_nulls(jsonb_build_object('parentId',plan->'parentId','proposedAt',plan->'proposedAt',
        'path',(select jsonb_agg(jsonb_build_object('kind',p->'kind','label',p->'label') order by n)
          from jsonb_array_elements(plan->'path') with ordinality x(p,n)
          having bool_and(coalesce(p->>'kind' in ('GROUP','SERVICE') and jsonb_typeof(p->'label')='string'
            and private.public_text_reason(p->>'label','TASK') is null,false)))))
      else '{}'::jsonb end;

  select case when c.version=(args->>'catalogVersion')::bigint then null else c.snapshot end
    into snapshot from private.catalog_state c where c.singleton;
  return result||jsonb_build_object('role','NEED','text','','known',known,'history',history,
    'catalog',snapshot,'businessEnabled',(select business_enabled from private.markets where id=d.market),
    'facts',(known-'service')||jsonb_build_object('intent','REQUEST','services',jsonb_build_array(plan),'locations',route),
    'confirmedPlaces',jsonb_array_length(route),'confirmedLocalities',route,'canRepeatMapQuestion',false)
    || case when areas @? '$[*] ? (@ != null)' then jsonb_build_object('confirmedAreas',areas) else '{}'::jsonb end;
end $$;
revoke all on function gateway.confirmed_map_context(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function gateway.confirmed_map_context(uuid,uuid,jsonb) to service_role;

create or replace function public.uskoci_interview_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language sql security invoker set search_path='' as $$
  select case when step in ('service.read','service.reserve','service.finish')
    then gateway.service_review_step(actor,session_key,step,args)
    when step='map.begin' and args?'catalogVersion'
    then gateway.confirmed_map_context(actor,session_key,args)
    when step in ('map.begin','map.reserve','map.finish','map.fail')
    then gateway.map_followup_step(actor,session_key,step,args)
    when step='begin' and args->>'role'='NEED'
    then gateway.interview_with_localities(actor,session_key,args)
    else gateway.focused_interview_step(actor,session_key,step,args) end
$$;
revoke all on function public.uskoci_interview_step(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.uskoci_interview_step(uuid,uuid,text,jsonb) to service_role;
notify pgrst,'reload schema';
