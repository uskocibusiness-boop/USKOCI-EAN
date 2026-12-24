-- Older clients may render two distinct Gemini texts for one request.
-- Existing links still use the original answer (or the sole map question).
-- Only a second visible text can use the new selector. Store no extra text.
alter table private.support_turn_links
  add column additional_reply boolean not null default false,
  drop constraint support_turn_links_owner_id_request_id_key,
  add unique (owner_id,request_id,additional_reply);

create function private.support_selected_answer(t private.turns,additional boolean) returns text
language sql immutable strict set search_path='' as $$
  select case
    when not additional then private.support_answer_text(t)
    -- Confirmed questions persisted before map_followup was introduced have
    -- no event. In both generations after_map_reply is the confirmed text.
    when t.state='DONE' and t.provider_reply and t.method='GEMINI'
      and nullif(btrim(t.answer,E' \r\n\t'),'') is not null
      and (t.map_followup is null or t.map_followup->>'state'='DONE')
      and nullif(btrim(t.after_map_reply,E' \r\n\t'),'') is not null then t.after_map_reply
  end
$$;
revoke all on function private.support_selected_answer(private.turns,boolean)
  from public,anon,authenticated,service_role;

create or replace function private.write_support(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  additional boolean:=body?'segment';
  t private.turns;
  result jsonb;
begin
  if not (body ?| array['draftId','turnId','segment']) then
    return private.write_support_before_turns(actor,op,body);
  end if;
  perform private.check_account(actor);
  if op is distinct from 'support.create' or body->>'topic' is distinct from 'SAFETY'
    or (additional and body->>'segment' is distinct from 'afterMap')
    or body-'topic'-'draftId'-'turnId'-'segment'-'text'<>'{}'::jsonb
    or jsonb_typeof(body->'text') is distinct from 'string'
    or jsonb_typeof(body->'draftId') is distinct from 'string'
    or jsonb_typeof(body->'turnId') is distinct from 'string'
    then perform private.fail('INVALID_INPUT'); end if;

  perform private.account_guard(actor);
  select x.* into t from private.turns x
    join private.drafts d on d.id=x.draft_id and d.owner_id=x.owner_id
    where x.owner_id=actor and x.request_id=(body->>'turnId')::uuid
      and d.id=(body->>'draftId')::uuid and d.stage<>'DELETED'
      and x.state='DONE' and x.method in ('GEMINI','LOCAL')
      and (not additional or d.kind='NEED')
      and private.support_selected_answer(x,additional) is not null
    for share of d,x;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  if exists(select from private.support_turn_links l where l.owner_id=actor and l.request_id=t.request_id
    and l.additional_reply=additional)
    then perform private.fail('REPORT_EXISTS'); end if;

  -- Existing throttle, receipt, notification, appeal and audit rules apply.
  result:=private.write_support_before_turns(actor,op,body-'draftId'-'turnId'-'segment');
  begin
    insert into private.support_turn_links(case_id,owner_id,request_id,draft_id,turn_version,additional_reply,answer_digest)
      values((result->>'id')::uuid,actor,t.request_id,t.draft_id,t.version,additional,
        extensions.digest(private.support_selected_answer(t,additional),'sha256'));
  exception when unique_violation then perform private.fail('REPORT_EXISTS');
  end;
  return result;
end $$;

create or replace function private.read_support(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  result jsonb:=private.read_support_before_turns(actor,op,body);
  preview text;
begin
  if op='support.get' and result->>'targetKind'='ASSISTANT' and result->>'mine'='false' then
    select left(regexp_replace(regexp_replace(private.support_selected_answer(t,l.additional_reply),
      '[^[:space:]@]+@[^[:space:]@]+','…','g'), '[+]?[0-9]([ .()/-]*[0-9]){6,}','…','g'),600)
      into preview from private.support_cases c
      join private.support_turn_links l on l.case_id=c.id and l.owner_id=c.owner_id
      join private.turns t on t.owner_id=l.owner_id and t.request_id=l.request_id
        and t.draft_id=l.draft_id and t.version=l.turn_version
      join private.drafts d on d.id=t.draft_id and d.owner_id=t.owner_id
      where c.id=(result->>'id')::uuid and c.topic='SAFETY' and c.owner_id<>actor
        and c.assignee_id=actor and c.status in ('IN_REVIEW','WAITING') and private.support_audited(actor,c)
        and d.stage<>'DELETED' and t.state='DONE' and t.method in ('LOCAL','GEMINI')
        and extensions.digest(private.support_selected_answer(t,l.additional_reply),'sha256')=l.answer_digest;
    return result||jsonb_build_object('excerpt',preview,'canRestrict',false,'ownPrivacy',false,
      'targetChanged',preview is null and result->>'canDecide'='true');
  end if;
  return result;
end $$;

revoke all on function private.read_support(uuid,text,jsonb),private.write_support(uuid,text,jsonb)
  from public,anon,authenticated,service_role;
