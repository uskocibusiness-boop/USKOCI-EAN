-- The work gallery is separate from both the profile picture and the
-- matching draft. The same JPEG and review pipeline as public job photos
-- applies, but only newly chosen, unattached files can enter the gallery.
alter table private.work_profiles add column photo_ids uuid[] not null default '{}'
  check (cardinality(photo_ids)<=6 and coalesce(array_ndims(photo_ids),1)=1);

-- The public list also checks the current policy on each read. A file
-- approved under an older policy must not reappear on resume.
create function private.work_photo_ids(owner_key uuid,selection uuid[]) returns uuid[]
language sql stable strict set search_path='' as $$
  select array(
    select m.id from unnest($2) with ordinality x(id,n)
      join private.media m on m.id=x.id and m.owner_id=$1 and m.kind='TASK_PHOTO'
      where private.photo_allowed(m) order by x.n)
$$;
revoke all on function private.work_photo_ids(uuid,uuid[]) from public,anon,authenticated,service_role;

create or replace function private.guard_public_photos() returns trigger language plpgsql set search_path = '' as $$
declare
  ids uuid[];
  actor uuid;
  purpose text;
  count_allowed integer;
begin
  if tg_table_name='accounts' then
    if new.avatar_id is null then return new; end if;
    actor:=new.id; purpose:='AVATAR'; ids:=array[new.avatar_id];
  elsif tg_table_name='work_profiles' then
    if cardinality(new.photo_ids)=0 then return new; end if;
    actor:=new.user_id; purpose:='TASK_PHOTO'; ids:=new.photo_ids;
  else
    if cardinality(new.media_ids)=0 then return new; end if;
    actor:=new.owner_id; purpose:='TASK_PHOTO'; ids:=new.media_ids;
  end if;
  -- Keep the referenced media locked until the public pointer is committed.
  perform f.id from private.media f where f.id=any(ids) and f.owner_id=actor order by f.id for share;
  select count(*) into count_allowed from private.media f
    where f.id=any(ids) and f.owner_id=actor and f.kind=purpose and private.photo_allowed(f);
  if count_allowed<>cardinality(ids) then perform private.fail('PHOTO_REVIEW_REQUIRED'); end if;
  return new;
end $$;
create trigger check_public_work_photos before insert or update of photo_ids,user_id on private.work_profiles
  for each row execute function private.guard_public_photos();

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
  if op='work.resume' and body?'previousIds' then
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

create or replace function private.read_work(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare target_user uuid:=coalesce((body->>'userId')::uuid,actor);
  answer jsonb:=private.work_record(actor,op,body);
  photos uuid[];
begin
  -- work_view itself feeds private AI drafts. Only add photos at the UI
  -- boundary. Owner preview follows the same public rules as a visitor.
  if op='work.person' then
    if actor<>target_user then answer:=answer #- '{work,excludedServiceIds}'; end if;
    if answer#>'{work,active}'='true'::jsonb then
      select private.work_photo_ids(w.user_id,w.photo_ids) into photos
        from private.work_profiles w where w.user_id=target_user and w.active and cardinality(w.photo_ids)>0;
      if cardinality(photos)>0 then
        answer:=jsonb_set(answer,'{work,photoIds}',to_jsonb(photos));
      end if;
    end if;
    return answer||jsonb_build_object('completed',(select count(*) from private.agreements g
      where g.state='DONE' and target_user in (g.owner_id,g.worker_id)));
  end if;
  if actor<>target_user then return answer-'excludedServiceIds'; end if;
  if answer is not null then
    select w.photo_ids into photos from private.work_profiles w where w.user_id=actor;
    if cardinality(photos)>0 then answer:=answer||jsonb_build_object('photoIds',photos); end if;
  end if;
  return answer;
end $$;

-- Called inside the existing restrictions, moderation and retention checks.
create or replace function private.listing_media_visible(actor uuid,media_id uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select from private.media m where m.id=media_id and m.state='ATTACHED'
    and (m.owner_id=actor or (not private.is_blocked(actor,m.owner_id) and (
      (m.kind='AVATAR' and private.allowed(m.owner_id)
        and exists(select from private.accounts a where a.id=m.owner_id and a.avatar_id=m.id))
      or (m.kind='TASK_PHOTO' and private.allowed(m.owner_id)
        and not private.profile_restricted(m.owner_id)
        and exists(select from private.work_profiles w
          where w.user_id=m.owner_id and w.active and m.id=any(w.photo_ids)))
      or (m.kind='TASK_PHOTO' and exists(select from private.jobs j
        where j.media_ids @> array[m.id] and private.visible_job(actor,j)))
    ))))
$$;

-- Report only the examples that are public at the time of the report.
create or replace function private.support_material(kind text,ref uuid,author uuid) returns jsonb
language plpgsql stable set search_path = '' as $$
declare value jsonb;
begin
  case kind
    when 'PERSON' then
      select jsonb_build_object('name',a.display_name,'bio',case when w.active then w.bio end,
        'media',array_remove(array[a.avatar_id],null)||case when w.active and cardinality(w.photo_ids)>0
          then private.work_photo_ids(a.id,w.photo_ids) else '{}'::uuid[] end) into value
        from private.accounts a left join private.work_profiles w on w.user_id=a.id
        where a.id=ref and a.id=author and a.status='ACTIVE';
    when 'TASK' then
      select jsonb_build_object('title',j.title,'description',j.description,'media',j.media_ids) into value
        from private.jobs j where j.id=ref and j.owner_id=author;
    when 'MESSAGE' then
      select jsonb_build_object('text',p.text_body,'media',array_remove(array[p.media_id],null)) into value
        from private.posts p where p.id=ref and p.author_id=author;
    when 'QUESTION' then
      select jsonb_build_object('text',q.question) into value from private.task_questions q
        where q.id=ref and q.author_id=author;
    when 'ANSWER' then
      select jsonb_build_object('text',q.answer) into value from private.task_questions q
        join private.jobs j on j.id=q.job_id where q.id=ref and j.owner_id=author and q.answer is not null;
    when 'REVIEW' then
      select jsonb_build_object('text',r.comment,'score',r.score) into value from private.reviews r
        where r.agreement_id=ref and r.author_id=author;
    when 'AGREEMENT' then
      select jsonb_build_object('agreement',g.id) into value from private.agreements g
        where g.id=ref and author in (g.owner_id,g.worker_id);
    else return null;
  end case;
  return value;
end $$;

create or replace function private.own_records(actor uuid) returns table(kind text,data jsonb)
language sql stable set search_path='' as $$
  select r.kind,case when r.kind='WORK_PROFILE' then r.data||coalesce((
      select jsonb_build_object('photoIds',private.export_photo_links($1,w.photo_ids))
        from private.work_profiles w where w.user_id=$1 and cardinality(w.photo_ids)>0
    ),'{}'::jsonb)
    when r.kind='WORK_OFFER' and r.data->>'mode'='ON_SITE'
      then r.data||coalesce(private.offer_scope($1,(r.data->>'serviceId')::uuid),'{}'::jsonb)
      else r.data end
    from private.records_before_offer_scopes($1) r
$$;
