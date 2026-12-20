-- Return the original field and zero-based index on a focused correction,
-- including a turn still awaiting a reply. Preserve the old JSON shape for
-- ordinary turns and for drafts created before focused editing existed.
-- The existing draft_view wrapper still appends pointHints and the profile
-- revision. No additional history query or access path is introduced.
create or replace function private.initial_draft_view(actor uuid, draft_id uuid) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'id',d.id,'role',d.kind,'market',d.market,'stage',d.stage,'version',d.version,
    'facts',d.facts,'missing',d.missing,'points',d.points,'mediaIds',d.attachments,
    'updatedAt',d.updated_at,'resultId',d.result_id,
    'turns',coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'requestId',t.request_id,
          'state',case when t.state in ('STARTED','SENT') and t.started_at<=now()-interval '90 seconds'
            then 'FAILED' else t.state end,
          'text',t.question,'reply',t.answer,'at',t.started_at
        ) || case when t.edit_focus is null then '{}'::jsonb
          else jsonb_build_object('focus',t.edit_focus,'version',t.version) end
        order by t.started_at, t.request_id
      )
      from (select tr.* from private.turns tr where tr.draft_id=d.id and tr.owner_id=d.owner_id
        order by tr.started_at desc,tr.request_id desc limit 60) t
    ),'[]'::jsonb)
  ) from private.drafts d where d.id=$2 and d.owner_id=actor and d.stage<>'DELETED'
$$;
