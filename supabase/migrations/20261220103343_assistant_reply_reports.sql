-- A SAFETY case can identify one reply, without storing the draft, prompt,
-- model payload or a second copy of the answer in support. Removing the
-- original turn (including on account closure) also removes the reference.
create table private.support_turn_links (
  case_id uuid primary key references private.support_cases on delete cascade,
  owner_id uuid not null,
  request_id uuid not null,
  draft_id uuid not null,
  turn_version integer not null,
  answer_digest bytea not null check (octet_length(answer_digest)=32),
  unique (owner_id,request_id),
  foreign key (owner_id,request_id) references private.turns on delete cascade
);
alter table private.support_turn_links enable row level security;
revoke all on private.support_turn_links from public,anon,authenticated,service_role;

-- Keep the normal target columns empty. A model response is never a report
-- against the author of the draft and cannot trigger a measure against them.
alter function private.write_support(uuid,text,jsonb) rename to write_support_before_turns;
create function private.write_support(actor uuid,op text,body jsonb) returns jsonb
language plpgsql set search_path = '' as $$
declare
  t private.turns;
  result jsonb;
begin
  if not (body ?| array['draftId','turnId']) then
    return private.write_support_before_turns(actor,op,body);
  end if;
  perform private.check_account(actor);
  if op is distinct from 'support.create' or body->>'topic' is distinct from 'SAFETY'
    or body-'topic'-'draftId'-'turnId'-'text'<>'{}'::jsonb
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
      and nullif(btrim(x.answer,E' \r\n\t'),'') is not null
    for share of d,x;
  if not found then perform private.fail('UNAVAILABLE'); end if;
  if exists(select from private.support_turn_links l where l.owner_id=actor and l.request_id=t.request_id)
    then perform private.fail('REPORT_EXISTS'); end if;

  -- Existing throttle, receipt, notification, appeal and audit rules apply.
  result:=private.write_support_before_turns(actor,op,body-'draftId'-'turnId');
  begin
    insert into private.support_turn_links(case_id,owner_id,request_id,draft_id,turn_version,answer_digest)
      values((result->>'id')::uuid,actor,t.request_id,t.draft_id,t.version,extensions.digest(t.answer,'sha256'));
  exception when unique_violation then perform private.fail('REPORT_EXISTS');
  end;
  return result;
end $$;

-- Lists and alerts do not carry draft or turn identifiers, or reply text.
create or replace function private.support_summary(actor uuid,c private.support_cases) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object('id',(c).id,'number',(c).case_number,'topic',(c).topic,
    'targetKind',case when (c).topic='SAFETY' and exists(select from private.support_turn_links l
      where l.case_id=(c).id and l.owner_id=(c).owner_id) then 'ASSISTANT' else (c).target_kind end,
    'status',(c).status,'version',(c).version,'updatedAt',(c).updated_at,
    'canClaim',(c).owner_id<>actor and private.support_claimable(actor,c),
    'unread',not exists(select from private.support_views v where v.case_id=(c).id
      and v.viewer_id=actor and v.version=(c).version))
$$;

-- Never trust an excerpt supplied by a client. Only the actual, unchanged
-- answer can appear in a current logged review, including an appeal. Mask
-- common contact formats as a precaution. This does not guarantee anonymity.
alter function private.read_support(uuid,text,jsonb) rename to read_support_before_turns;
create function private.read_support(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  result jsonb:=private.read_support_before_turns(actor,op,body);
  preview text;
begin
  if op='support.get' and result->>'targetKind'='ASSISTANT' and result->>'mine'='false' then
    select left(regexp_replace(regexp_replace(t.answer,
      '[^[:space:]@]+@[^[:space:]@]+','…','g'), '[+]?[0-9]([ .()/-]*[0-9]){6,}','…','g'),600)
      into preview from private.support_cases c
      join private.support_turn_links l on l.case_id=c.id and l.owner_id=c.owner_id
      join private.turns t on t.owner_id=l.owner_id and t.request_id=l.request_id
        and t.draft_id=l.draft_id and t.version=l.turn_version
      join private.drafts d on d.id=t.draft_id and d.owner_id=t.owner_id
      where c.id=(result->>'id')::uuid and c.topic='SAFETY' and c.owner_id<>actor
        and c.assignee_id=actor and c.status in ('IN_REVIEW','WAITING') and private.support_audited(actor,c)
        and d.stage<>'DELETED' and t.state='DONE' and t.method in ('LOCAL','GEMINI')
        and extensions.digest(t.answer,'sha256')=l.answer_digest;
    return result||jsonb_build_object('excerpt',preview,'canRestrict',false,'ownPrivacy',false,
      'targetChanged',preview is null and result->>'canDecide'='true');
  end if;
  return result;
end $$;

revoke all on function private.read_support(uuid,text,jsonb),private.read_support_before_turns(uuid,text,jsonb),
  private.write_support(uuid,text,jsonb),private.write_support_before_turns(uuid,text,jsonb),
  private.support_summary(uuid,private.support_cases) from public,anon,authenticated,service_role;
