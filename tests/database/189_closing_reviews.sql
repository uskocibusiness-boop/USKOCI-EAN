-- Samo za lokalni ugovorni test u istoj BEGIN / ROLLBACK transakciji sa 00_fixture.sql.
-- Nema pomeranja vremena, ručnih izmena ocena, dogovora ili stanja naloga.
-- Jedina zamena za spoljni korak je ishod Auth-a na novom probnom korisniku, kao u 32_closure.sql.
do $closing_reviews$
declare
  owner_leaves boolean;
  publisher uuid;
  painter uuid;
  visitor uuid;
  departing uuid;
  remaining uuid;
  job_key uuid;
  deal uuid;
  sid uuid;
  ticket uuid;
  req uuid;
  ack jsonb;
  replay jsonb;
  agreement_ref jsonb;
  survivor_ref jsonb;
  removed_ref jsonb;
  own_given jsonb;
  page jsonb;
  detail jsonb;
  expected_status text;
  peer_stars integer;
  removed_stars integer;
  peer_text text;
  removed_text text;
begin
  foreach owner_leaves in array array[true,false] loop
    publisher:=pg_temp.person('Jana');
    painter:=pg_temp.person('Vera','RS',true);
    visitor:=pg_temp.person('Ognjen');
    job_key:=pg_temp.task(publisher);
    deal:=pg_temp.pick(publisher,pg_temp.apply_for(painter,job_key));
    agreement_ref:=jsonb_build_object('id',deal);
    departing:=case when owner_leaves then publisher else painter end;
    remaining:=case when owner_leaves then painter else publisher end;
    survivor_ref:=jsonb_build_object('id',remaining);
    removed_ref:=jsonb_build_object('id',departing);
    own_given:=survivor_ref||'{"direction":"GIVEN"}'::jsonb;
    peer_stars:=case when owner_leaves then 4 else 5 end;
    removed_stars:=case when owner_leaves then 5 else 4 end;
    peer_text:='Saradnja je bila uredna.';
    removed_text:='Rad je završen na vreme.';
    sid:=gen_random_uuid();
    req:=gen_random_uuid();
    insert into auth.users(id,email_confirmed_at) values(publisher,now()),(painter,now());
    insert into auth.sessions(id,user_id) values(sid,departing);

    perform private.write_domain(painter,'agreements.submit',agreement_ref||'{"version":1,"confirm":true}');
    perform private.write_domain(publisher,'agreements.confirm',agreement_ref||'{"version":2,"confirm":true}');
    perform private.write_domain(departing,'agreements.review',agreement_ref||jsonb_build_object(
      'version',3,'confirm',true,'score',removed_stars,'detail',removed_text));
    perform pg_temp.expect(private.read_domain(visitor,'agreements.reviews',survivor_ref)->'items'='[]'::jsonb,
      'pre uzvratne ocene nema javnog prikaza');
    perform private.write_domain(remaining,'agreements.review',agreement_ref||jsonb_build_object(
      'version',3,'confirm',true,'score',peer_stars,'detail',peer_text));

    page:=private.read_domain(visitor,'agreements.reviews',survivor_ref);
    perform pg_temp.expect(jsonb_array_length(page->'items')=1
      and page#>>'{items,0,author,id}'=departing::text
      and page#>>'{items,0,comment}'=removed_text
      and (page#>>'{person,rating}')::numeric=removed_stars
      and page#>>'{person,reviews}'='1','javni komentar i prosek pre zatvaranja');
    page:=private.read_domain(visitor,'agreements.reviews',removed_ref);
    perform pg_temp.expect(jsonb_array_length(page->'items')=1
      and page#>>'{items,0,author,id}'=remaining::text and page#>>'{items,0,comment}'=peer_text
      and (page#>>'{person,rating}')::numeric=peer_stars
      and private.read_domain(remaining,'agreements.reviews',own_given)#>>'{items,0,recipient,id}'=departing::text,
      'uzvratna ocena je objavljena i vidi se na spisku datih ocena');
    perform pg_temp.expect((select count(*)=2 and bool_and(private.review_public(r))
      from private.reviews r where r.agreement_id=deal),'oba zapisa su javna dok su oba naloga aktivna');

    perform set_config('request.jwt.claims',jsonb_build_object('sub',departing,'session_id',sid,
      'role','authenticated','exp',extract(epoch from now()+interval '1 hour')::bigint)::text,true);
    set local role authenticated;
    ack:=public.uskoci_commit('account.close','{"confirm":true}',req);
    replay:=public.uskoci_commit('account.close','{"confirm":true}',req);
    reset role;
    ticket:=(ack->>'id')::uuid;
    perform pg_temp.expect(ack=replay and ack->>'status'='CLOSING' and ticket is not null,
      'ponovljeni zahtev vraća istu potvrdu');

    foreach expected_status in array array['CLOSING','REMOVED'] loop
      if expected_status='REMOVED' then
        -- Ista simulacija kao u 32. Obuhvata isključivo upravo kreirani probni identitet.
        perform pg_temp.expect(private.account_auth_ready(departing,ticket),
          'nema nerešenih predmeta, priloga ili spora');
        delete from auth.users u where u.id=departing
          and exists(select from auth.sessions s where s.user_id=u.id and s.id=sid)
          and exists(select from private.account_closures q where q.id=ticket and q.user_id=u.id);
        if not found then raise exception 'Nema odgovarajućeg probnog identiteta'; end if;
        perform private.account_housekeeping();
      end if;
      perform pg_temp.expect((select a.status=expected_status
        and (q.completed_at is not null)=(expected_status='REMOVED')
        from private.accounts a join private.account_closures q on q.user_id=a.id
        where a.id=departing and q.id=ticket)
        and (exists(select from auth.users u where u.id=departing))=(expected_status='CLOSING')
        and (exists(select from auth.sessions s where s.user_id=departing))=(expected_status='CLOSING')
        and exists(select from auth.users u where u.id=remaining),
        'stanje i završetak zahtevaju odgovarajući ishod Auth-a');

      perform pg_temp.expect((select r.hidden and r.comment is null and r.score=removed_stars
        and not private.review_public(r) from private.reviews r
        where r.agreement_id=deal and r.author_id=departing and r.recipient_id=remaining)
        and (select not r.hidden and r.comment=peer_text and r.score=peer_stars from private.reviews r
        where r.agreement_id=deal and r.author_id=remaining and r.recipient_id=departing),
        'prvi komentar je uklonjen, obe tehničke ocene i sadržaj drugog autora ostaju');

      page:=private.read_domain(visitor,'work.person',jsonb_build_object('userId',remaining));
      perform pg_temp.expect(page->'ratings'='[]'::jsonb and page#>'{person,rating}'='null'::jsonb
        and page#>>'{person,reviews}'='0'
        and private.read_domain(visitor,'agreements.reviews',survivor_ref)->'items'='[]'::jsonb
        and private.read_domain(remaining,'agreements.reviews',own_given)->'items'='[]'::jsonb,
        'nema javnog komentara, proseka ili veze ka nedostupnom primaocu');
      begin
        perform private.read_domain(visitor,'work.person',jsonb_build_object('userId',departing));
        raise exception 'Javni profil zatvorenog naloga je dostupan';
      exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;
      begin
        perform private.read_domain(visitor,'agreements.reviews',removed_ref);
        raise exception 'Lista ocena zatvorenog naloga je dostupna';
      exception when raise_exception then if sqlerrm<>'UNAVAILABLE' then raise; end if; end;

      detail:=private.read_domain(remaining,'agreements.get',agreement_ref);
      perform pg_temp.expect(detail->>'state'='DONE' and detail->>'amount'='100001'
        and detail->'person'='null'::jsonb and detail->>'restricted'='true'
        and jsonb_array_length(detail->'reviews')=1 and detail#>>'{reviews,0,mine}'='true'
        and (detail#>>'{reviews,0,score}')::integer=peer_stars and detail#>>'{reviews,0,comment}'=peer_text,
        'druga strana zadržava iznos i svoju ocenu u završenom dogovoru bez prikaza zatvorenog naloga');
    end loop;
    perform set_config('request.jwt.claims','{}',true);
  end loop;
end $closing_reviews$;
