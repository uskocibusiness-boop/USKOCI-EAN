-- The owner can still read an older conversation. Indicate when starting
-- another edit from that version would overwrite a newer work profile.
create or replace function private.draft_view(actor uuid,draft_id uuid) returns jsonb
language sql stable set search_path = '' as $$
  select private.initial_draft_view(actor,draft_id)||jsonb_build_object(
    'baseProfileVersion',d.base_profile_version,'pointHints',d.point_hints,
    'publicMediaIds',d.public_photos,'photoStates',coalesce((
      select jsonb_agg((private.photo_status(f,r,null)-'language')||
        jsonb_build_object('at',coalesce(f.attached_at,f.created_at)) order by x.n)
      from unnest(d.attachments) with ordinality x(id,n)
      join private.media f on f.id=x.id and f.owner_id=d.owner_id and f.kind='TASK_PHOTO' and f.state='ATTACHED'
      left join private.photo_reviews r on r.media_id=f.id and r.owner_id=f.owner_id and r.sha256=f.sha256
        and r.kind=f.kind and r.is_current and r.policy=private.photo_policy()
    ),'[]'::jsonb)) ||
    case when d.kind='WORKER' and d.stage in ('EMPTY','ASK','READY')
        and d.base_profile_version is distinct from coalesce((
          select w.version from private.work_profiles w where w.user_id=d.owner_id),0)
      then '{"profileChanged":true}'::jsonb else '{}'::jsonb end
    from private.drafts d where d.id=$2 and d.owner_id=actor and d.stage<>'DELETED'
$$;
