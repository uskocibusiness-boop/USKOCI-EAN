-- Explicit sharing is independent from the review. All fixtures are synthetic.
do $$
declare
  author uuid:=pg_temp.person('Miša');
  outsider uuid:=pg_temp.person('Ana');
  draft uuid:=gen_random_uuid(); job uuid;
  a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  payload jsonb; doc jsonb;
begin
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    select x,author,'TASK_PHOTO','image/jpeg',1024,repeat('1',64),'READY' from unnest(array[a,b,c]) x;
  payload:=jsonb_build_object('id',draft,'version',0,'mediaIds',array[a,b,c]);
  perform private.write_domain(author,'drafts.photos',payload);
  doc:=private.draft_view(author,draft);
  perform pg_temp.expect(doc->'publicMediaIds'='[]' and doc#>>'{photoStates,0,state}'='UNREVIEWED'
    and doc#>>'{photoStates,2,mediaId}'=c::text and doc#>>'{photoStates,0,at}' is not null
    and not(doc#>'{photoStates,0}'?'language') and private.draft_view(outsider,draft) is null,
    'a new chat photo defaults to private with no extra read');
  payload:=payload||'{"version":1}'::jsonb;
  begin
    perform private.write_domain(author,'drafts.photos',payload||jsonb_build_object('publicMediaIds',array[a,a]));
    raise exception 'duplicated selection';
  exception when raise_exception then if sqlerrm<>'INVALID_MEDIA' then raise; end if; end;
  begin
    perform private.write_domain(author,'drafts.photos',payload||jsonb_build_object('publicMediaIds',array[gen_random_uuid()]));
    raise exception 'unrelated selection';
  exception when raise_exception then if sqlerrm<>'INVALID_MEDIA' then raise; end if; end;
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,reason,finished_at)
    select m.owner_id,gen_random_uuid(),m.id,m.kind,m.sha256,private.photo_policy(),'ALLOW','OK',clock_timestamp()
    from private.media m where m.id in (a,c);
  perform pg_temp.expect(private.draft_view(author,draft)->'publicMediaIds'='[]',
    'reviewing a picture never selects it');
  perform private.write_domain(author,'drafts.photos',payload||jsonb_build_object('publicMediaIds',array[c,b,a]));
  perform private.write_domain(author,'drafts.photos',jsonb_build_object('id',draft,'version',2,'mediaIds',array[a,b]));
  doc:=private.draft_view(author,draft);
  perform pg_temp.expect(doc->'publicMediaIds'=to_jsonb(array[b,a]) and doc#>>'{photoStates,0,state}'='ALLOW'
    and exists(select from private.media where id=c and state='REMOVED'),'trim selection on removal without reordering');
  update private.drafts set stage='READY',facts='{"title":"Krečenje","description":"Zidovi dve sobe.",
    "services":[{"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}],
    "people":1,"schedule":{"kind":"FLEXIBLE"},"priceMode":"OFFERS","locations":["Novi Sad"]}',
    points='[{"placeId":"gn:3194360","latitude":45.25483,"longitude":19.8319,"confirmed":true}]' where id=draft;
  begin
    perform private.write_domain(author,'tasks.publish',jsonb_build_object('draftId',draft,'version',3));
    raise exception 'published unapproved photo';
  exception when raise_exception then if sqlerrm<>'PHOTO_REVIEW_REQUIRED' then raise; end if; end;
  perform private.write_domain(author,'drafts.photos',
    jsonb_build_object('id',draft,'version',3,'mediaIds',array[a,b],'publicMediaIds',array[a]));
  perform pg_temp.expect(exists(select from private.media where id=b and state='ATTACHED'),
    'deselect keeps private picture until publishing');
  job:=(private.write_domain(author,'tasks.publish',jsonb_build_object('draftId',draft,'version',4))->>'id')::uuid;
  perform pg_temp.expect(exists(select from private.jobs where id=job and media_ids=array[a]) and
    exists(select from private.media where id=b and state='REMOVED' and purge_after is not null),
    'publish selected photo only and retire unused attachments');
  perform private.write_domain(author,'drafts.remove',jsonb_build_object('id',draft,'version',5));
  perform pg_temp.expect(exists(select from private.media where id=a and state='ATTACHED'),
    'remove draft history without deleting a published attachment');
end $$;
