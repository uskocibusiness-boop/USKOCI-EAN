-- A new street in the same city must invalidate only the old stop.
-- Run after track_draft_controls, which preserves unchanged coarser labels.
create function private.track_map_request() returns trigger
language plpgsql set search_path = '' as $$
declare
  lookup jsonb := new.facts->'mapRequest';
  query_list jsonb := lookup->'queries';
begin
  if new.stage in ('PUBLISHED','DELETED') or lookup is null then
    new.facts := new.facts-'mapRequest';
  elsif lookup is distinct from old.facts->'mapRequest' then
    if new.stage not in ('ASK','READY') or jsonb_typeof(query_list) is distinct from 'array'
       or jsonb_array_length(query_list) not between 1 and 12
       or jsonb_array_length(query_list) is distinct from jsonb_array_length(new.facts->'locations')
       or exists(select from jsonb_array_elements(query_list) q where jsonb_typeof(q) not in ('string','null') or length(q#>>'{}')>200)
       or not exists(select from jsonb_array_elements(query_list) q where jsonb_typeof(q)='string') then
      perform private.fail('INVALID_DRAFT');
    end if;
    update private.turns set places_changed=true
      where owner_id=new.owner_id and draft_id=new.id and request_id=(lookup->>'turnId')::uuid
        and version=old.version and state='DONE' and provider_reply;
    if not found then perform private.fail('INVALID_DRAFT'); end if;
    new.points := '[]';
    select coalesce(jsonb_agg(case when q='null'::jsonb and
      old.facts->'locations'->(n::int-1)=new.facts->'locations'->(n::int-1) then
      coalesce(old.points->(n::int-1),old.point_hints->(n::int-1)) else null end order by n),'[]')
      into new.point_hints from jsonb_array_elements(query_list) with ordinality as e(q,n);
  elsif new.points<>'[]'::jsonb then
    -- The confirmed pin and its verified name supersede the private search.
    new.facts := new.facts-'mapRequest';
  end if;
  return new;
end $$;
revoke all on function private.track_map_request() from public,anon,authenticated;
create trigger track_private_map_request before update of facts,points,stage on private.drafts
  for each row when (new.kind='NEED' and (old.facts?'mapRequest' or new.facts?'mapRequest'))
  execute function private.track_map_request();
