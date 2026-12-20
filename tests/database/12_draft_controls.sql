do $$
declare
  worker uuid:=pg_temp.person('Petra','RS',true); one uuid; two uuid; author uuid:=pg_temp.person('Ana');
  temp_id uuid:=gen_random_uuid(); doc jsonb; media uuid:=gen_random_uuid();
begin
  one:=(private.write_domain(worker,'work.edit','{"version":1}')->>'id')::uuid;
  two:=(private.write_domain(worker,'work.edit','{"version":1}')->>'id')::uuid;
  perform pg_temp.expect(private.read_domain(worker,'drafts.get',jsonb_build_object('id',one))->>'baseProfileVersion'='1',
    'remember profile version');
  perform private.write_domain(worker,'work.accept',jsonb_build_object('draftId',one,'version',1,'profileVersion',1));
  begin perform private.write_domain(worker,'work.accept',jsonb_build_object('draftId',two,'version',1,'profileVersion',2));
    raise exception 'overwritten newer profile';
  exception when raise_exception then if sqlerrm<>'PROFILE_CHANGED' then raise; end if; end;
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    values(media,author,'TASK_PHOTO','image/jpeg',1024,repeat('1',64),'READY');
  perform private.write_domain(author,'drafts.photos',jsonb_build_object('id',temp_id,'version',0,'mediaIds',array[media]));
  doc:=private.read_domain(author,'drafts.get',jsonb_build_object('id',temp_id));
  perform pg_temp.expect(doc->>'stage'='EMPTY' and doc#>>'{mediaIds,0}'=media::text,
    'photo before text creates no listing');
  update private.drafts set facts='{"services":[{"modes":["ON_SITE"]}],"locations":["Novi Sad","Beograd"]}',
    points='[{"confirmed":true,"placeId":"gn:3194360"},{"confirmed":true,"placeId":"gn:792680"}]' where id=temp_id;
  update private.drafts set facts=jsonb_set(facts,'{locations,1}','"Niš"'),points='[]' where id=temp_id;
  doc:=private.read_domain(author,'drafts.get',jsonb_build_object('id',temp_id));
  perform pg_temp.expect(doc#>>'{pointHints,0,placeId}'='gn:3194360' and doc#>>'{pointHints,1}' is null and
    doc->'points'='[]','retain only the unchanged pin');
end $$;
