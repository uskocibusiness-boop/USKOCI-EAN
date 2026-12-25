-- Lokalna proba sa 00_fixture.sql unutar iste transakcije sa završnim ROLLBACK.
-- Redosled dva uređaja simuliraju uzastopni domenski pozivi istog vlasnika.
do $gallery_accept$
declare
  painter uuid:=pg_temp.person('Tara','RS',true);
  viewer uuid:=pg_temp.person('Luka');
  ref jsonb:=jsonb_build_object('userId',painter);
  samples uuid[]:=array[gen_random_uuid(),gen_random_uuid()];
  draft_key uuid;
  original jsonb;
  paused jsonb;
  cmd jsonb;
  stale_ids jsonb;
  refreshed jsonb;
  reply jsonb;
begin
  insert into private.media(id,owner_id,kind,mime,bytes,sha256,state)
    select m.id,painter,'TASK_PHOTO','image/jpeg',768,repeat('c',64),'READY' from unnest(samples) m(id);
  insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,reason,finished_at)
    select painter,gen_random_uuid(),m.id,m.kind,m.sha256,private.photo_policy(),'ALLOW','OK',now()
    from private.media m where m.id=any(samples);

  -- Prvi uređaj otvara nacrt na pauzi dok još nema radova.
  perform private.write_domain(painter,'work.pause','{"version":1}');
  draft_key:=(private.write_domain(painter,'work.edit','{"version":2}')->>'id')::uuid;
  select to_jsonb(d) into strict original from private.drafts d where d.id=draft_key;
  cmd:=jsonb_build_object('draftId',draft_key,'version',1,'profileVersion',2,'confirmCapacity',true);
  perform pg_temp.expect(original@>'{"stage":"READY","version":1,"base_profile_version":2}'
    and not (private.read_domain(painter,'work.profile','{}')?'photoIds'),'nacrt je otvoren uz praznu galeriju');

  -- Drugi uređaj čuva dve slike. Nacrt, verzija profila i pauza ostaju isti.
  perform private.write_domain(painter,'work.photos',jsonb_build_object(
    'version',2,'previousIds','[]'::jsonb,'mediaIds',samples,'confirm',true));
  select to_jsonb(w) into strict paused from private.work_profiles w where w.user_id=painter;
  perform pg_temp.expect(paused@>'{"version":2,"active":false}' and paused->'photo_ids'=to_jsonb(samples)
    and (select to_jsonb(d)=original from private.drafts d where d.id=draft_key)
    and not (private.draft_view(painter,draft_key)?'profileChanged')
    and private.read_domain(viewer,'work.person',ref)->'work'='null'::jsonb,
    'čuvanje radova ne prekida nacrt niti objavljuje galeriju');

  -- I prazan prethodni spisak i iste slike u drugom redosledu moraju biti odbijeni.
  foreach stale_ids in array array['[]'::jsonb,jsonb_build_array(samples[2],samples[1])] loop
    begin
      perform private.write_domain(painter,'work.accept',cmd||jsonb_build_object('previousIds',stale_ids));
      raise exception 'work.accept je prihvatio zastarelu galeriju';
    exception when raise_exception then
      if sqlerrm<>'STALE' then raise; end if;
    end;
    perform pg_temp.expect((select to_jsonb(w)=paused from private.work_profiles w where w.user_id=painter)
      and (select to_jsonb(d)=original from private.drafts d where d.id=draft_key)
      and not private.media_visible(viewer,samples[1]) and not private.media_visible(viewer,samples[2]),
      'posle STALE i profil i nacrt ostaju netaknuti, a fotografije privatne');
  end loop;

  -- Posle osvežavanja ista potvrda menja samo previousIds.
  refreshed:=private.read_domain(painter,'work.profile','{}')->'photoIds';
  perform pg_temp.expect(refreshed=to_jsonb(samples),'vlasnik vidi tačan novi izbor');
  reply:=private.write_domain(painter,'work.accept',cmd||jsonb_build_object('previousIds',refreshed));
  perform pg_temp.expect(reply=jsonb_build_object('id',painter,'version',3)
    and (select active and version=3 and photo_ids=samples from private.work_profiles where user_id=painter)
    and (select stage='PUBLISHED' and version=2 and result_id=painter from private.drafts where id=draft_key)
    and private.read_domain(viewer,'work.person',ref)#>'{work,photoIds}'=refreshed
    and private.media_visible(viewer,samples[1]) and private.media_visible(viewer,samples[2]),
    'isti nacrt aktivira profil sa tačno potvrđenim radovima');

  -- Stariji klijent izostavlja ključ čak i kada sačuvani profil na pauzi ima radove.
  perform private.write_domain(painter,'work.pause','{"version":3}');
  draft_key:=(private.write_domain(painter,'work.edit','{"version":4}')->>'id')::uuid;
  reply:=private.write_domain(painter,'work.accept',jsonb_build_object(
    'draftId',draft_key,'version',1,'profileVersion',4,'confirmCapacity',true));
  perform pg_temp.expect(reply=jsonb_build_object('id',painter,'version',5)
    and (select active and version=5 and photo_ids=samples from private.work_profiles where user_id=painter)
    and (select stage='PUBLISHED' and result_id=painter from private.drafts where id=draft_key)
    and private.read_domain(viewer,'work.person',ref)#>'{work,photoIds}'=refreshed,
    'bez previousIds stariji klijent i dalje aktivira pauzirani profil i čuva galeriju');
end $gallery_accept$;
