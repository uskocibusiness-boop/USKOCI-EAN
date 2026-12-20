-- A work profile that changed on another device cannot be overwritten
-- implicitly by an older conversation. Keep confirmed stops at the same
-- position when another stop changes. Re-submit a complete ordered list
-- before publishing. A hint does not itself grant publishing rights.
alter table private.drafts add column base_profile_version integer;
alter table private.drafts add column point_hints jsonb not null default '[]';
update private.drafts d set base_profile_version=coalesce((select version from private.work_profiles
  where user_id=d.owner_id),0) where d.kind='WORKER' and d.stage not in ('DELETED','PUBLISHED');
create function private.draft_controls() returns trigger
language plpgsql set search_path = '' as $$
declare slot_key text;
begin
  if tg_op='INSERT' then
    if new.kind='WORKER' then
      new.base_profile_version:=coalesce((select version from private.work_profiles where user_id=new.owner_id),0);
    end if;
    return new;
  end if;
  if new.stage='DELETED' or new.points<>'[]' then new.point_hints:='[]';
  elsif old.facts is distinct from new.facts then
    slot_key:=case when new.kind='NEED' then 'locations' else 'areas' end;
    if exists(select from jsonb_array_elements(new.facts->'services') svc where svc->'modes'?'ON_SITE') then
      select coalesce(jsonb_agg(case when old.facts->slot_key->(n::int-1)=label then
         coalesce(old.points->(n::int-1),old.point_hints->(n::int-1)) else null end order by n),'[]')
        into new.point_hints from jsonb_array_elements(new.facts->slot_key) with ordinality as wanted(label,n);
    else new.point_hints:='[]'; end if;
  end if;
  if new.stage='PUBLISHED' and old.stage<>'PUBLISHED' and new.kind='WORKER' and
    old.base_profile_version+1 is distinct from (select version from private.work_profiles where user_id=new.owner_id)
    then perform private.fail('PROFILE_CHANGED'); end if;
  return new;
end $$;
create trigger track_draft_controls before insert or update on private.drafts
  for each row execute function private.draft_controls();

alter function private.draft_view(uuid,uuid) rename to initial_draft_view;
create function private.draft_view(actor uuid,draft_id uuid) returns jsonb
language sql stable set search_path = '' as $$
  select private.initial_draft_view(actor,draft_id)||jsonb_build_object(
    'baseProfileVersion',d.base_profile_version,'pointHints',d.point_hints)
    from private.drafts d where d.id=$2 and d.owner_id=actor and d.stage<>'DELETED'
$$;

alter function private.write_drafts(uuid,text,jsonb) rename to update_drafts;
create function private.write_drafts(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
begin
  if op='drafts.photos' and (body->>'version')::int=0 and jsonb_array_length(body->'mediaIds')>0 then
    insert into private.drafts(id,owner_id,kind,market)
      select (body->>'id')::uuid,actor,'NEED',a.market from private.accounts a where a.id=actor
      on conflict(id) do nothing;
  end if;
  return private.update_drafts(actor,op,body);
end $$;
