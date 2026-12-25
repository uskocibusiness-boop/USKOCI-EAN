-- The decision belongs to the accepted profile. A separate private draft
-- or an absent public description must never create that decision.
do $$
declare
  person_id uuid:=pg_temp.person('Ema');
  viewer uuid:=pg_temp.person('Leo');
  draft_id uuid:=gen_random_uuid();
  edit_id uuid;
  packet jsonb;
  draft_facts jsonb;
  published jsonb;
  sid uuid:=gen_random_uuid();
  service jsonb:='{"services":[{"id":"a1300000-0000-4000-8000-000000000159",
    "label":"Časovi engleskog jezika","modes":["REMOTE"],"capacity":"PRIVATE"}]}';
begin
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(draft_id,person_id,'WORKER','RS','READY',1,service||'{"bioSkipped":true}'::jsonb);
  perform private.write_domain(person_id,'work.accept',jsonb_build_object('draftId',draft_id,'version',1,'profileVersion',0));
  perform private.write_domain(person_id,'drafts.remove',jsonb_build_object('id',draft_id,'version',2));
  perform private.write_domain(person_id,'work.pause','{"version":1}');
  perform private.write_domain(person_id,'work.resume','{"version":2}');
  edit_id:=(private.write_domain(person_id,'work.edit','{"version":3}')->>'id')::uuid;
  draft_facts:=private.read_domain(person_id,'drafts.get',jsonb_build_object('id',edit_id))->'facts';
  perform pg_temp.expect(draft_facts @> '{"bioSkipped":true}' and not (draft_facts ?| array['bio','bioSuggestion']),
    'the approved decision survives removal of chat history and pause/resume');
  foreach packet in array array[
    private.read_domain(person_id,'work.profile',jsonb_build_object('userId',person_id)),
    private.read_domain(viewer,'work.profile',jsonb_build_object('userId',person_id)),
    private.read_domain(viewer,'work.person',jsonb_build_object('userId',person_id))->'work'
  ] loop
    perform pg_temp.expect(packet ? 'services' and packet->>'bio' is null
      and not (packet ?| array['bioSkipped','bio_skipped','bioSuggestion']),
      'no public or owner profile view exposes the private decision');
  end loop;

  -- A new approved bio supersedes the earlier refusal. Declining a later
  -- suggestion leaves that approved text intact alongside the decision.
  update private.drafts set facts=(facts-'bioSkipped')||'{"bio":"Držim časove."}' where id=edit_id;
  perform private.write_domain(person_id,'work.accept',jsonb_build_object('draftId',edit_id,'version',1,'profileVersion',3));
  edit_id:=(private.write_domain(person_id,'work.edit','{"version":4}')->>'id')::uuid;
  select facts into draft_facts from private.drafts where id=edit_id;
  perform pg_temp.expect(draft_facts->>'bio'='Držim časove.' and not (draft_facts?'bioSkipped'),
    'a new approved description clears the earlier decision');
  update private.drafts set facts=facts||'{"bioSkipped":true}' where id=edit_id;
  perform private.write_domain(person_id,'work.accept',jsonb_build_object('draftId',edit_id,'version',1,'profileVersion',4));
  edit_id:=(private.write_domain(person_id,'work.edit','{"version":5}')->>'id')::uuid;
  select facts into draft_facts from private.drafts where id=edit_id;
  perform pg_temp.expect(draft_facts @> '{"bio":"Držim časove.","bioSkipped":true}',
    'declining a replacement keeps both the approved text and the private decision');
  published:=private.read_domain(viewer,'work.profile',jsonb_build_object('userId',person_id));
  perform pg_temp.expect(published->>'bio'='Držim časove.' and not (published?'bioSkipped'),
    'the approved text remains the only published description');

  -- A draft that was not accepted must not change the profile.
  update private.drafts set facts=(facts-'bioSkipped')-'bio' where id=edit_id;
  draft_id:=(private.write_domain(person_id,'work.edit','{"version":5}')->>'id')::uuid;
  perform pg_temp.expect((select facts @> '{"bio":"Držim časove.","bioSkipped":true}' from private.drafts where id=draft_id),
    'an unapproved edit never changes the next fork');
  perform private.write_domain(person_id,'work.accept',jsonb_build_object('draftId',edit_id,'version',1,'profileVersion',5));
  edit_id:=(private.write_domain(person_id,'work.edit','{"version":6}')->>'id')::uuid;
  perform pg_temp.expect((select not (facts ?| array['bio','bioSkipped','bioSuggestion']) from private.drafts where id=edit_id),
    'removing the description does not count as a refusal');

  -- An undecided suggestion stays in its own conversation. A completely
  -- separate account starts with no implicit decision.
  insert into private.drafts(id,owner_id,kind,market,stage,version,facts)
    values(gen_random_uuid(),viewer,'WORKER','RS','READY',1,service||'{"bioSuggestion":"Predlog."}'::jsonb)
    returning id into draft_id;
  perform private.write_domain(viewer,'work.accept',jsonb_build_object('draftId',draft_id,'version',1,'profileVersion',0));
  edit_id:=(private.write_domain(viewer,'work.edit','{"version":1}')->>'id')::uuid;
  perform pg_temp.expect((select not (facts ?| array['bio','bioSkipped','bioSuggestion']) from private.drafts where id=edit_id),
    'no suggestion or decision passes to an independent empty profile');

  -- Exercise the owner-only input sent to the next model decision.
  update private.drafts set facts=facts||'{"bioSkipped":true}' where id=edit_id;
  perform private.write_domain(viewer,'work.accept',jsonb_build_object('draftId',edit_id,'version',1,'profileVersion',1));
  edit_id:=(private.write_domain(viewer,'work.edit','{"version":2}')->>'id')::uuid;
  insert into auth.users(id,email_confirmed_at,is_anonymous) values(viewer,now(),false);
  insert into auth.sessions(id,user_id,created_at) values(sid,viewer,now());
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  update private.model_limits set enabled=true,model='gemini-fixture',max_turn_tokens=65536,
    day_tokens=null,user_day_tokens=null where singleton;
  packet:=public.uskoci_interview_step(viewer,sid,'begin',jsonb_build_object('draftId',edit_id,
    'requestId',gen_random_uuid(),'role','WORKER','version',1,'text','Dodajte i časove španskog.'));
  perform pg_temp.expect(packet->>'state'='ACQUIRED' and packet->'facts' @> '{"bioSkipped":true}',
    'the first new worker prompt receives the private refusal');
end $$;
