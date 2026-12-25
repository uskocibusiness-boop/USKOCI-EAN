-- The same task may have several applications and agreements. Show the
-- existing counterpart only in the recipient's own in-app list. Never add
-- a name to stored events, the shared summary, push data or public questions.
create or replace function private.alert_row(e private.alert_events)
returns jsonb language plpgsql stable set search_path = '' as $$
declare
  total integer:=1;
  unseen integer:=case when e.read_at is null then 1 else 0 end;
  summary jsonb:=private.alert_summary(e,'INBOX');
  peer uuid;
  other_name text;
begin
  if e.message_group is not null then
    select count(*),count(*) filter (where x.read_at is null) into total,unseen
      from private.alert_events x where x.recipient_id=e.recipient_id and x.message_group=e.message_group
        and (x.created_at,x.id)<=(e.created_at,e.id) and private.alert_visible(x);
  end if;

  -- A full summary always carries byAgreement (price_mode is NOT NULL).
  -- A reduced summary only contains cue, even for a previously visible task.
  if auth.uid()=e.recipient_id and summary?'byAgreement' then
    if e.kind in ('APPLICATION','OFFER') and e.data?'actorId'
        and e.cue in ('APPLICATION','OFFER','DECLINED','WITHDRAWN','TASK_CANCELLED') then
      select case when e.recipient_id=j.owner_id then a.worker_id else j.owner_id end into peer
        from private.applications a join private.jobs j on j.id=a.job_id
        where a.id=(e.data->>'applicationId')::uuid and a.job_id=(e.data->>'taskId')::uuid
          and e.recipient_id in (j.owner_id,a.worker_id);
      if peer is distinct from (e.data->>'actorId')::uuid then peer:=null; end if;
    elsif e.kind='MESSAGE' then
      -- The visible post belongs to this thread. A group has no application.
      select case when e.recipient_id=j.owner_id then a.worker_id else j.owner_id end into peer
        from private.threads t join private.applications a on a.id=t.application_id and a.job_id=t.job_id
        join private.jobs j on j.id=t.job_id
        where t.id=(e.data->>'threadId')::uuid and e.recipient_id in (j.owner_id,a.worker_id);
      if peer is distinct from (e.data->>'actorId')::uuid then peer:=null; end if;
    elsif e.kind in ('SELECTION','AGREEMENT','REVIEW','REMINDER') then
      -- This is the other participant, not necessarily the author of a review.
      select case when e.recipient_id=g.owner_id then g.worker_id else g.owner_id end into peer
        from private.agreements g join private.jobs j on j.id=g.job_id and j.owner_id=g.owner_id
        where g.id=(e.data->>'agreementId')::uuid
          and (case when e.kind='REMINDER' then g.state<>'DONE' else g.job_id=(e.data->>'taskId')::uuid end)
          and e.recipient_id in (g.owner_id,g.worker_id) and g.state<>'CANCELLED'
          and (e.kind<>'REVIEW' or exists(select from private.reviews r
            where r.agreement_id=g.id and private.review_public(r)));
    end if;
    if peer is not null and not private.contact_restricted(e.recipient_id,peer)
        and private.allowed(peer) and not private.profile_restricted(peer) then
      -- Match active_person's display rule without aggregating all ratings again.
      select p.display_name into other_name from private.accounts p where p.id=peer and p.status='ACTIVE';
    end if;
  end if;
  return jsonb_build_object('id',e.id,'kind',e.kind,'read',unseen=0,'createdAt',e.created_at,
    'count',total,'unreadCount',unseen,'summary',summary)
    || case when other_name is null then '{}'::jsonb else jsonb_build_object('otherName',other_name) end;
end $$;
