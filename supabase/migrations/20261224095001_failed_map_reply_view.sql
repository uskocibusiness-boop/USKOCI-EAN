-- Expose only a terminal failure on the current owner's saved point revision.
-- No expiry inference or new request. A new message or moved pin supersedes it.
create or replace function private.initial_draft_view(actor uuid, draft_id uuid) returns jsonb
language plpgsql stable set search_path = '' as $$
begin
  return (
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
          ) || case when t.state='DONE' and t.accepts_map_ack and t.provider_reply and t.map_lookup
            and t.places_changed and t.answer='' then '{"mapAck":true}'::jsonb else '{}'::jsonb end
            || case when t.latest and t.map_followup->>'state'='FAILED'
              and d.kind='NEED' and d.stage='ASK' and t.version=d.version-2
              and d.facts#>>'{mapNext,turnId}'=t.request_id::text and not (d.facts?'afterMap')
              and d.points<>'[]'::jsonb and t.state='DONE' and t.provider_reply and t.after_map_reply is null
              then '{"mapFollowupFailed":true}'::jsonb else '{}'::jsonb end
            || case when t.repeat_of is null then '{}'::jsonb
            else jsonb_build_object('repeatOf',t.repeat_of) end
            || case when t.state='DONE' and cardinality(t.chat_media_ids)>0
            then jsonb_build_object('chatMediaIds',t.chat_media_ids) else '{}'::jsonb end
            || case when t.after_map_reply is not null and d.facts#>>'{afterMap,turnId}' is distinct from t.request_id::text
              then jsonb_build_object('afterMapReply',t.after_map_reply) else '{}'::jsonb end
            || case when t.version is null then '{}'::jsonb
            else jsonb_build_object('version',t.version) end
            || case when t.edit_focus is null then '{}'::jsonb
            else jsonb_build_object('focus',t.edit_focus) end
          order by t.started_at,t.version,(t.state='FAILED') desc,t.request_id
        )
        from (
          select r.*,(lead(r.request_id) over w is null) as latest,
            case when d.kind='NEED' and d.stage not in ('BLOCK','REVIEW')
              and r.state in ('DONE','FAILED') and lag(r.state) over w='FAILED'
              and r.question=lag(r.question) over w
              and r.version=lag(r.version) over w
              and r.edit_focus is not distinct from lag(r.edit_focus) over w
              and r.location_shared=lag(r.location_shared) over w
              and r.chat_media_digest is not distinct from lag(r.chat_media_digest) over w
              -- Empty captions only identify a retry with the same ordered attachments.
              and (r.chat_media_digest is not null or
                   (r.question<>'' and cardinality(r.chat_media_ids)=0 and lag(cardinality(r.chat_media_ids)) over w=0))
            then lag(r.request_id) over w end repeat_of
          from (select tr.* from private.turns tr where tr.draft_id=d.id and tr.owner_id=d.owner_id
            order by tr.started_at desc,tr.version desc,(tr.state='FAILED'),tr.request_id desc limit 60) r
          window w as (order by r.started_at,r.version,(r.state='FAILED') desc,r.request_id)
        ) t
      ),'[]'::jsonb)
    ) from private.drafts d where d.id=$2 and d.owner_id=actor and d.stage<>'DELETED'
  );
end
$$;
