-- A radius profile needs one confirmed centre for every selected location.
-- Named territories have their own checks and never use radius pins.
create function private.worker_coverage_guard() returns trigger
language plpgsql set search_path = '' as $$
declare
  labels jsonb;
  centres integer;
begin
  if tg_op='INSERT' then
    -- work.edit forks an owner-only draft. Show the existing exceptions by
    -- name even before another interview turn, without changing work_view.
    if new.stage='READY' and jsonb_typeof(new.facts->'excludedServiceIds')='array' then
      select jsonb_agg(jsonb_build_object('id',s.id,'label',s.label) order by x.n)
        into labels from jsonb_array_elements_text(new.facts->'excludedServiceIds') with ordinality x(id,n)
        join private.services s on s.id::text=x.id and s.kind='SERVICE';
      if labels is not null then
        new.facts:=jsonb_set(new.facts,'{excludedServices}',labels);
      end if;
    end if;
    return new;
  end if;

  if new.stage='DELETED' or new.facts?'territoryIds' or new.points='[]'::jsonb then return new; end if;
  centres:=jsonb_array_length(new.points);
  if centres not between 1 and 12
      or jsonb_typeof(new.facts->'radiusKm') is distinct from 'number'
      or new.facts->>'radiusKm' !~ '^([1-9][0-9]?|[1-4][0-9]{2}|500)$'
      or not exists(select from jsonb_array_elements(new.facts->'services') s where s->'modes'?'ON_SITE')
      or exists(select from jsonb_array_elements(new.points) p where p->'confirmed' is distinct from 'true'::jsonb)
    then perform private.fail('LOCATION_REQUIRED'); end if;

  -- Older, already confirmed single-centre drafts did not store labels.
  -- This exception never applies to a new selection of points.
  if not (new.facts?'areas') and centres=1 and new.points=old.points
      and old.stage='READY' and new.stage='PUBLISHED' then return new; end if;
  if jsonb_typeof(new.facts->'areas') is distinct from 'array' then perform private.fail('LOCATION_REQUIRED'); end if;
  if jsonb_array_length(new.facts->'areas')<>centres then perform private.fail('LOCATION_REQUIRED'); end if;
  return new;
end $$;

create trigger guard_worker_coverage before insert or update of points,stage on private.drafts
  for each row when (new.kind='WORKER') execute function private.worker_coverage_guard();
revoke all on function private.worker_coverage_guard() from public,anon,authenticated,service_role;
