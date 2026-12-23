-- A confirmed pin can be in a different town from the first suggestion.
-- Expose only names from the public place registry to the existing interview
-- request. Stored route keys and historical point receipts stay unchanged.
create function gateway.interview_with_localities(actor uuid,session_key uuid,args jsonb)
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
  select jsonb_agg(p.name order by x.n) into labels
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

create or replace function public.uskoci_interview_step(actor uuid,session_key uuid,step text,args jsonb)
returns jsonb language sql security invoker set search_path='' as $$
  select case when step in ('service.read','service.reserve','service.finish')
    then gateway.service_review_step(actor,session_key,step,args)
    when step in ('map.begin','map.reserve','map.finish','map.fail')
    then gateway.map_followup_step(actor,session_key,step,args)
    when step='begin' and args->>'role'='NEED'
    then gateway.interview_with_localities(actor,session_key,args)
    else gateway.focused_interview_step(actor,session_key,step,args) end
$$;
revoke all on function public.uskoci_interview_step(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.uskoci_interview_step(uuid,uuid,text,jsonb) to service_role;
notify pgrst,'reload schema';
