-- Ne zavisi od reda za Auth. Pristup grupama ostaje kroz account.export i account.page.
-- Novi podaci su samo veze s metapodacima iz MEDIA, u izvornom redosledu.
create function private.export_photo_links(actor uuid,selection uuid[]) returns uuid[]
language sql stable strict set search_path='' as $$
  select array(
    select m.id from unnest($2) with ordinality x(id,n)
      join private.media m on m.id=x.id and m.owner_id=$1 and m.kind='TASK_PHOTO' and m.state='ATTACHED'
      order by x.n)
$$;
revoke all on function private.export_photo_links(uuid,uuid[]) from public,anon,authenticated,service_role;

create or replace function private.own_records(actor uuid) returns table(kind text,data jsonb)
language sql stable set search_path='' as $$
  select r.kind,r.data from private.records_before_map_questions($1) r where r.kind not in ('DRAFT','INTERVIEW')
  union all
  select 'DRAFT',jsonb_build_object('id',d.id,'role',d.kind,'market',d.market,'stage',d.stage,
    'facts',private.active_interview_facts(d.facts),'missing',d.missing,'confirmedPoints',d.points,'pointHints',d.point_hints,
    'mediaIds',private.export_photo_links($1,d.attachments),
    'publicMediaIds',private.export_photo_links($1,d.public_photos),
    'resultId',d.result_id,'createdAt',d.created_at,'updatedAt',d.updated_at)
    from private.drafts d where d.owner_id=$1 and d.stage<>'DELETED'
  union all
  select 'INTERVIEW',jsonb_build_object('draftId',t.draft_id,'text',t.question,'reply',t.answer,
    'state',t.state,'method',t.method,'startedAt',t.started_at,'finishedAt',t.finished_at,
    'chatMediaIds',case when t.state='DONE' and d.kind='NEED'
      then private.export_photo_links($1,t.chat_media_ids) else '{}'::uuid[] end)
    from private.turns t join private.drafts d on d.id=t.draft_id and d.owner_id=t.owner_id
    where t.owner_id=$1 and d.stage<>'DELETED'
  union all
  select 'INTERVIEW_FOLLOWUP',jsonb_build_object('draftId',t.draft_id,'startedAt',t.started_at,'reply',t.after_map_reply)
    from private.turns t join private.drafts d on d.id=t.draft_id and d.owner_id=t.owner_id
    where t.owner_id=$1 and d.stage<>'DELETED' and t.after_map_reply is not null
      and d.facts#>>'{afterMap,turnId}' is distinct from t.request_id::text
$$;
