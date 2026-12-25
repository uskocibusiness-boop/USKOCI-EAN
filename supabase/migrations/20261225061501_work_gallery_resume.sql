create or replace function private.write_work(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare result jsonb; profile private.work_profiles; chosen uuid[]; item uuid;
begin
  -- Work samples have their own optimistic check. Updating them must not
  -- invalidate an open WORKER draft. Never take a file from another context.
  if op='work.photos' then
    perform private.check_account(actor);
    if body->'confirm' is distinct from 'true'::jsonb
      or jsonb_typeof(body->'previousIds') is distinct from 'array'
      or jsonb_typeof(body->'mediaIds') is distinct from 'array'
      then perform private.fail('INVALID_INPUT'); end if;
    if jsonb_array_length(body->'mediaIds')>6 then perform private.fail('INVALID_INPUT'); end if;
    perform 1 from private.accounts where id=actor for update;
    select * into profile from private.work_profiles where user_id=actor for update;
    if not found or body->'version' is distinct from to_jsonb(profile.version)
        or body->'previousIds' is distinct from to_jsonb(profile.photo_ids)
      then perform private.fail('STALE'); end if;
    select array(select value::uuid from jsonb_array_elements_text(body->'mediaIds') with ordinality x(value,n)
      order by n) into chosen;
    if (select count(distinct id) from unnest(chosen) id)<>cardinality(chosen)
      then perform private.fail('INVALID_INPUT'); end if;
    foreach item in array chosen loop
      if not item=any(profile.photo_ids) then perform private.attach_media(actor,item,'TASK_PHOTO'); end if;
    end loop;
    update private.work_profiles set photo_ids=chosen,updated_at=now() where user_id=actor;
    foreach item in array profile.photo_ids loop
      if not item=any(chosen) then perform private.retire_media(item); end if;
    end loop;
    return jsonb_build_object('id',actor,'version',profile.version,'photoIds',chosen);
  end if;
  -- A second device may have changed the gallery while the owner
  -- was deciding whether to resume a paused profile.
  -- A conversation edit can resume the same paused profile. Older clients omit previousIds.
  if op in ('work.resume','work.accept') and body?'previousIds' then
    perform 1 from private.accounts where id=actor for update;
    select * into profile from private.work_profiles where user_id=actor for update;
    if not found or body->'previousIds' is distinct from to_jsonb(profile.photo_ids)
      then perform private.fail('STALE'); end if;
  end if;
  result:=private.write_work_profile(actor,op,body);
  if op in ('work.accept','work.resume') and exists(
    select from private.offers o where o.user_id=actor and o.capacity='BUSINESS'
  ) then
    if not exists(select from private.accounts a join private.markets m on m.id=a.market
        where a.id=actor and m.business_enabled and m.state<>'CLOSED') then
      perform private.fail('BUSINESS_UNAVAILABLE');
    end if;
    if body->'confirmCapacity' is distinct from 'true'::jsonb then perform private.fail('CAPACITY_REQUIRED'); end if;
  end if;
  if op in ('work.accept','work.resume') and exists(
    select from private.work_profiles w join private.offers o on o.user_id=w.user_id
    join private.service_reach r on r.requested=o.service_id and r.offered=any(w.excluded)
    where w.user_id=actor and cardinality(w.excluded)>0
  ) then perform private.fail('INVALID_EXCLUSION'); end if;
  return result;
end $$;
