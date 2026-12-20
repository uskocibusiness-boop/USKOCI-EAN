-- A private, participant-specific summary in both list and detail views.
-- Does not add a cancellation penalty or change any review, selection or
-- scheduling rule. Existing access, event and location filters stay in force.
create or replace function private.agreement_view(actor uuid,g private.agreements,j private.jobs,details boolean default false)
returns jsonb language plpgsql stable set search_path = '' as $$
declare
  owner boolean:=actor=g.owner_id;
  person_id uuid:=case when owner then g.worker_id else g.owner_id end;
  a private.applications;
  restricted boolean:=private.contact_restricted(g.owner_id,g.worker_id) or not private.allowed(person_id);
  task jsonb;
  item jsonb;
  reviewed boolean;
  ended private.agreement_events;
  note private.agreement_events;
  reason text;
begin
  if g.id is null or j.id is distinct from g.job_id or actor not in (g.owner_id,g.worker_id)
    then perform private.fail('UNAVAILABLE'); end if;
  task:=private.job_card(actor,j);
  if restricted and not owner then
    task:=task||jsonb_build_object('owner',jsonb_build_object('id',null,'name',null,'avatarId',null,
      'rating',null,'reviews',0),'title','…','places','[]'::jsonb,'restricted',true);
  end if;
  select * into a from private.applications where id=g.application_id;
  reviewed:=g.state='DONE' and exists(select from private.reviews r where r.agreement_id=g.id and r.author_id=actor);
  item:=jsonb_build_object('id',g.id,'version',g.version,'taskId',g.job_id,'applicationId',g.application_id,
    'person',case when not restricted then private.person(person_id) end,
    'owner',owner,'state',g.state,'updatedAt',g.updated_at,'agreedAt',g.agreed_at,
    'restricted',restricted,'covers',a.covers,'capacity',a.capacity,'amount',g.amount,'basis',a.basis,
    'currency',j.currency,'task',task,'submittedAt',g.submitted_at,'dueAt',g.due_at,'problemAt',g.problem_at,
    'doneAt',g.done_at,'autoDone',g.auto_done,'cancelByMe',g.cancel_by=actor,'cancelUntil',g.cancel_until,
    'reviewed',reviewed,'reviewUntil',g.done_at+interval '336 hours',
    'mayReview',coalesce(g.state='DONE' and g.done_at+interval '336 hours'>now() and not reviewed and not restricted,false));
  -- Only the final transition can explain a cancellation. cancel_by is
  -- deliberately cleared when a pending proposal is closed. updated_at is
  -- a mutable sorting key, not evidence of the time the parties ended work.
  if g.state='CANCELLED' then
    select * into ended from private.agreement_events x where x.agreement_id=g.id
      order by x.id desc limit 1;
    if ended.kind in ('CANCELLED','CANCEL_ACCEPTED') and ended.actor in (g.owner_id,g.worker_id) then
      if ended.kind='CANCELLED' then
        note:=ended;
      else
        -- Never reuse an older rejected, expired or retracted proposal.
        select * into note from private.agreement_events x where x.agreement_id=g.id and x.id<ended.id
          order by x.id desc limit 1;
        if note.kind is distinct from 'CANCEL_PROPOSED' or note.actor is null
          or note.actor not in (g.owner_id,g.worker_id) or note.actor=ended.actor then
          note.detail:=null;
        end if;
      end if;
      if note.actor=actor or (not restricted and not note.private_detail) then
        reason:=nullif(btrim(note.detail),'');
      end if;
      item:=item||jsonb_build_object('cancellation',jsonb_build_object(
        'kind',case when ended.kind='CANCEL_ACCEPTED' then 'MUTUAL' else 'UNILATERAL' end,
        'at',ended.created_at,
        'byMe',case when ended.kind='CANCELLED' then ended.actor=actor end,
        'reason',case when not details and char_length(reason)>110 then left(reason,109)||'…' else reason end));
    end if;
  end if;
  if not details then return item; end if;
  return item||jsonb_build_object(
    'description',case when not coalesce((task->>'restricted')::boolean,false) then j.description end,
    'mediaIds',case when not restricted and not coalesce((task->>'restricted')::boolean,false) then j.media_ids else '{}'::uuid[] end,
    'exactPlaces',case when j.mode='ON_SITE' and not restricted and g.state not in ('DONE','CANCELLED')
      and not coalesce((task->>'restricted')::boolean,false) then private.job_locations(g.job_id,true) end,
    'hasGroup',not restricted and exists(select from private.threads t where t.id=j.id and private.can_chat(actor,t,false)),
    'canMessage',not restricted and exists(select from private.threads t where t.id=a.id and private.can_chat(actor,t,true)),
    'events',(select coalesce(jsonb_agg(jsonb_build_object('kind',e.kind,'mine',e.actor=agreement_view.actor,'at',e.created_at,
      'detail',case when e.actor=agreement_view.actor or (not restricted and not e.private_detail) then e.detail end) order by e.id),'[]')
      from (select * from private.agreement_events x where x.agreement_id=g.id order by x.id desc limit 50) e),
    'reviews',(select coalesce(jsonb_agg(jsonb_build_object('mine',r.author_id=actor,'score',r.score,'comment',r.comment,
      'published',private.review_public(r),'at',r.created_at) order by r.created_at),'[]')
      from private.reviews r where r.agreement_id=g.id and (r.author_id=actor or (not restricted and private.review_public(r)))))
  ;
end $$;
