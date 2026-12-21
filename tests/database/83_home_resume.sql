-- Synthetic conversations only. 00_fixture.sql supplies accounts and rollback.
create function pg_temp.started_draft(person uuid,role_name text,phase text,details jsonb,
    age_of_draft interval default interval '1 hour',outcome text default 'DONE')
returns uuid language plpgsql as $$
declare
  draft uuid:=gen_random_uuid();
  touched timestamptz:=statement_timestamp()-age_of_draft;
begin
  insert into private.drafts(id,owner_id,kind,market,stage,facts,version,created_at,updated_at)
    values(draft,person,role_name,'RS',phase,'{"services":[]}'::jsonb||details,1,touched,touched);
  if outcome is not null then
    insert into private.turns(owner_id,request_id,draft_id,version,state,question,answer,method,
        provider_reply,started_at,finished_at)
      values(person,gen_random_uuid(),draft,0,outcome,'Privatna poruka',
        case when outcome='DONE' then 'Privatan odgovor' end,'GEMINI',outcome='DONE',touched,touched);
  end if;
  return draft;
end $$;

do $$
declare
  author uuid:=pg_temp.person('Autor');
  other_person uuid:=pg_temp.person('Drugi');
  worker uuid:=pg_temp.person('Radnik','RS',true);
  need uuid;
  profile uuid;
  newer uuid;
  ready uuid;
  skipped text;
  actual jsonb;
  original_feed jsonb;
  body jsonb;
  offer jsonb:='{"intent":"OFFER","services":[{"id":"a1300000-0000-4000-8000-000000000005",
    "label":"Krečenje zidova","modes":["ON_SITE"],"capacity":"PRIVATE"}]}';
begin
  perform pg_temp.expect(not has_function_privilege('authenticated','private.read_home(uuid,text,jsonb)','execute')
    and not has_function_privilege('anon','private.read_home(uuid,text,jsonb)','execute'),
    'home stays behind the authenticated gateway');

  original_feed:=private.read_domain(author,'home.feed','{}');
  perform pg_temp.expect(not (original_feed?'resume'),'no resume without a draft');

  -- No result for a copied work profile until the person actually starts a conversation.
  profile:=(private.write_domain(worker,'work.edit','{"version":1}')->>'id')::uuid;
  perform pg_temp.expect(profile is not null and not (private.read_domain(worker,'home.feed','{}')?'resume'),
    'opening the work editor alone does not create a shortcut');
  perform pg_temp.started_draft(author,'NEED','EMPTY','{}','1 hour',null);
  perform pg_temp.started_draft(author,'NEED','ASK','{}');
  perform pg_temp.started_draft(author,'NEED','ASK','{"intent":"REQUEST"}','1 hour','FAILED');
  perform pg_temp.started_draft(author,'NEED','ASK','{"intent":"REQUEST"}','720 hours');
  perform pg_temp.started_draft(author,'NEED','ASK','{"intent":"REQUEST"}','31 days');
  perform pg_temp.started_draft(author,'NEED','BLOCK','{"intent":"REQUEST"}');
  perform pg_temp.started_draft(author,'NEED','REVIEW','{"intent":"REQUEST"}');
  perform pg_temp.started_draft(author,'WORKER','ASK',offer||'{"intent":"REQUEST"}');
  foreach skipped in array array['TALK','UNCLEAR','FIND','OFFER'] loop
    perform pg_temp.started_draft(author,'NEED','ASK',offer||jsonb_build_object('intent',skipped));
  end loop;
  perform pg_temp.expect(private.read_domain(author,'home.feed','{}')=original_feed,
    'empty, failed, stale, greeting, mismatched and blocked conversations leave the feed untouched');

  need:=pg_temp.started_draft(author,'NEED','ASK',
    '{"intent":"REQUEST","title":"Privatan naslov","locations":["Privatno mesto"]}','719 hours');
  actual:=private.read_domain(author,'home.feed','{}');
  perform pg_temp.expect(actual->'resume'=jsonb_build_object('id',need,'role','NEED','stage','ASK') and
    actual-'resume'=original_feed,
    'only three fields, no text, suggested place or address, even under newer ineligible rows');
  body:=jsonb_build_object('ownerId',author,'draftId',need,'role','NEED');
  perform pg_temp.expect(not (private.read_domain(other_person,'home.feed',body)?'resume'),
    'body cannot select the actor or another person’s draft');
  newer:=pg_temp.started_draft(author,'WORKER','ASK',offer,'2 hours');
  perform pg_temp.expect(private.read_domain(author,'home.feed','{}')->'resume'=
    jsonb_build_object('id',newer,'role','WORKER','stage','ASK'),'one most recent conversation across both roles');
  perform private.write_domain(author,'drafts.remove',jsonb_build_object('id',newer,'version',1));
  perform pg_temp.expect(private.read_domain(author,'home.feed','{}')#>>'{resume,id}'=need::text,
    'deleting the latest draft restores the previous eligible shortcut');
  perform private.write_domain(author,'drafts.remove',jsonb_build_object('id',need,'version',1));
  perform pg_temp.expect(not (private.read_domain(author,'home.feed','{}')?'resume'),'last eligible draft removed');

  profile:=pg_temp.started_draft(worker,'WORKER','ASK',offer-'intent','10 minutes');
  perform pg_temp.expect(private.read_domain(worker,'home.feed','{}')#>>'{resume,id}'=profile::text,
    'older attested work interview with service and no intent');
  perform private.write_domain(worker,'work.pause','{"version":1}');
  perform pg_temp.expect(not (private.read_domain(worker,'home.feed','{}')?'resume'),
    'a stale work profile revision cannot be resumed');

  ready:=pg_temp.started_draft(author,'NEED','READY','{"intent":"REQUEST","title":"Krečenje zidova",
    "description":"Dve prazne sobe. Bela boja.","people":1,"services":[
      {"id":"a1300000-0000-4000-8000-000000000005","label":"Krečenje zidova","modes":["ON_SITE"]}],
    "schedule":{"kind":"FLEXIBLE"},"priceMode":"MY_PRICE","priceBasis":"TOTAL",
    "price":{"minor":100001,"currency":"RSD"},"locations":["Novi Sad"]}');
  perform private.write_domain(author,'drafts.points',jsonb_build_object('id',ready,'version',1,'points',
    '[{"placeId":"gn:3194360","latitude":45.25483,"longitude":19.8319,"confirmed":true,"note":"Privatan ulaz"}]'::jsonb));
  actual:=private.read_domain(author,'home.feed','{}');
  perform pg_temp.expect(actual->'resume'=jsonb_build_object('id',ready,'role','NEED','stage','READY')
    and actual::text not like '%Privatan ulaz%','ready but not yet published');
  perform private.write_domain(author,'tasks.publish',jsonb_build_object('draftId',ready,'version',2));
  perform pg_temp.expect(not (private.read_domain(author,'home.feed','{}')?'resume'),
    'publishing removes the shortcut without deleting the interview');
end $$;
