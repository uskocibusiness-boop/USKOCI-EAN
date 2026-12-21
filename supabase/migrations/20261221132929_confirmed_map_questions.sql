-- A draft has a single active follow-up. Keep only the assistant's text on
-- the original turn once a whole route is confirmed. It is never appended to
-- turns.answer, which is used for the model's history. Draft removal already
-- deletes the owning turns. Never copy a lookup, point, note or user text.
alter table private.turns add column after_map_reply text
  check (after_map_reply is null or (char_length(after_map_reply) between 1 and 600
    and state='DONE' and provider_reply and method is not distinct from 'GEMINI'));

create function private.keep_map_question() returns trigger
language plpgsql set search_path='' as $$
declare
  d record;
  question_text text;
begin
  -- Also catch an older, already confirmed draft on its first replacement.
  -- This avoids reprocessing or rewriting all existing conversations.
  if old.points='[]'::jsonb then d:=new; else d:=old; end if;
  question_text:=d.facts#>>'{afterMap,reply}';
  if jsonb_typeof(d.facts#>'{afterMap,reply}') is distinct from 'string'
    or char_length(question_text) not between 1 and 600 or btrim(question_text)=''
    or jsonb_typeof(d.facts->'locations') is distinct from 'array'
    then return null; end if;
  if jsonb_array_length(d.points)<>jsonb_array_length(d.facts->'locations')
    or exists(select from jsonb_array_elements(d.points) p where p->'confirmed' is distinct from 'true'::jsonb)
    then return null; end if;
  update private.turns t set after_map_reply=question_text
    where t.owner_id=d.owner_id and t.draft_id=d.id and t.request_id::text=d.facts#>>'{afterMap,turnId}'
      and t.state='DONE' and t.provider_reply and t.method='GEMINI' and t.version<d.version
      and t.answer<>question_text and t.after_map_reply is null;
  return null;
end $$;
revoke all on function private.keep_map_question() from public,anon,authenticated,service_role;
create trigger keep_map_question after update of points,facts on private.drafts
  for each row when (old.market='RS' and old.kind='NEED' and new.stage<>'DELETED'
    and old.facts?'afterMap' and (
      (old.points='[]'::jsonb and new.points<>'[]'::jsonb and old.facts->'afterMap'=new.facts->'afterMap')
      or (old.points<>'[]'::jsonb and old.facts#>>'{afterMap,turnId}' is distinct from new.facts#>>'{afterMap,turnId}')))
  execute function private.keep_map_question();

-- While active, facts.afterMap is still gated by the editor and save receipt.
-- Only earlier confirmed follow-ups appear as history, once per original turn.
create or replace function private.initial_draft_view(actor uuid, draft_id uuid) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'id',d.id,'role',d.kind,'market',d.market,'stage',d.stage,'version',d.version,
    'facts',private.active_interview_facts(d.facts),'missing',d.missing,'points',d.points,'mediaIds',d.attachments,
    'updatedAt',d.updated_at,'resultId',d.result_id,
    'turns',coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'requestId',t.request_id,
          'state',case when t.state in ('STARTED','SENT') and t.started_at<=now()-interval '90 seconds'
            then 'FAILED' else t.state end,
          'text',t.question,'reply',case when t.provider_reply then t.answer end,
          'placesChanged',t.places_changed,'at',t.started_at
        ) || case when t.state='DONE' and cardinality(t.chat_media_ids)>0
          then jsonb_build_object('chatMediaIds',t.chat_media_ids) else '{}'::jsonb end
          || case when t.after_map_reply is not null and d.facts#>>'{afterMap,turnId}' is distinct from t.request_id::text
            then jsonb_build_object('afterMapReply',t.after_map_reply) else '{}'::jsonb end
          || case when t.edit_focus is null then '{}'::jsonb
          else jsonb_build_object('focus',t.edit_focus,'version',t.version) end
        order by t.started_at, t.request_id
      )
      from (select tr.* from private.turns tr where tr.draft_id=d.id and tr.owner_id=d.owner_id
        order by tr.started_at desc,tr.request_id desc limit 60) t
    ),'[]'::jsonb)
  ) from private.drafts d where d.id=$2 and d.owner_id=actor and d.stage<>'DELETED'
$$;

-- The current question remains part of the DRAFT record. Past ones follow
-- their owner's transcript, including the same deletion and access rules.
alter function private.own_records(uuid) rename to records_before_map_questions;
create function private.own_records(actor uuid) returns table(kind text,data jsonb)
language sql stable set search_path='' as $$
  select * from private.records_before_map_questions($1)
  union all
  select 'INTERVIEW_FOLLOWUP',jsonb_build_object('draftId',t.draft_id,'startedAt',t.started_at,'reply',t.after_map_reply)
    from private.turns t join private.drafts d on d.id=t.draft_id and d.owner_id=t.owner_id
    where t.owner_id=$1 and d.stage<>'DELETED' and t.after_map_reply is not null
      and d.facts#>>'{afterMap,turnId}' is distinct from t.request_id::text
$$;
revoke all on function private.own_records(uuid),private.records_before_map_questions(uuid)
  from public,anon,authenticated,service_role;
