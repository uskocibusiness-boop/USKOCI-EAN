create or replace FUNCTION private.alert_summary(e private.alert_events, preview text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  result jsonb:=jsonb_build_object('cue',coalesce(e.cue,e.kind));
  j private.jobs;
  selected record;
  public_title text;
  coarse_place text;
  -- INBOX is selected by the authenticated in-app reader alone.
  own_inbox boolean:=preview='INBOX' and e.recipient_id=auth.uid();
  ended_title boolean:=false;
begin
  if preview='INBOX' then preview:='PLACE'; end if;
  if preview is null or preview not in ('TASK','PLACE') or e.kind in ('SUPPORT','ACCOUNT')
    or not private.alert_visible(e) then return result; end if;
  if e.kind='MESSAGE' then
    select task.* into j from private.threads t join private.jobs task on task.id=t.job_id
      where t.id=(e.data->>'threadId')::uuid;
  elsif e.kind in ('SELECTION','AGREEMENT','REVIEW','REMINDER') then
    select task as task,
      case when own_inbox and ((e.kind='AGREEMENT' and e.cue in ('CONFIRMED','AUTO_CONFIRMED')) or e.kind='REVIEW')
          and g.state='DONE' and task.state in ('FILLED','CLOSED','FINISHED') and task.owner_id=g.owner_id
          and task.id=(e.data->>'taskId')::uuid
        then not private.profile_restricted(g.worker_id)
          and not private.contact_restricted(g.owner_id,g.worker_id)
          and (e.kind<>'REVIEW' or exists(select from private.reviews r
            where r.agreement_id=g.id and private.review_public(r)))
        else false end as case_title
      into selected from private.agreements g join private.jobs task on task.id=g.job_id
      where g.id=(e.data->>'agreementId')::uuid and e.recipient_id in (g.owner_id,g.worker_id);
    if found then j:=selected.task; ended_title:=selected.case_title; end if;
  else
    select task.* into j from private.jobs task where task.id=(e.data->>'taskId')::uuid;
  end if;
  if j.id is null or (e.data?'taskId' and j.id<>(e.data->>'taskId')::uuid)
    or private.task_restricted(j.id) or private.profile_restricted(j.owner_id)
    or not private.visible_job(e.recipient_id,j) or private.contact_restricted(e.recipient_id,j.owner_id)
    then return result; end if;
  if (private.is_open(j) or (ended_title and private.service_key(j.title)
        !~ '\y(?:kontakt\w*|pozovi\w*|zovite|javi(?:te)?|(?:vajber|viber|whatsapp|telegram|instagram|imejl|mejl|email)\w*)\y'))
    and char_length(j.title)<=100 and j.title ~ '^[[:alpha:] ,–-]+$'
    and private.public_text_reason(j.title,'TASK') is null
    and private.service_key(j.title) !~ '\y(?:ul|ulic\w*|bulevar\w*|trg\w*|adres\w*|ulaz\w*|sprat\w*|stan br|broj\w*|bb|cesta|naselj\w*|blok\w*|rrug\w*|street|avenue|road|floor|apartment|flat|https?|www)\y'
    then public_title:=j.title;
  else
    -- Keep the curated category on the lock screen and when visibility is uncertain.
    select s.label into public_title from private.services s where s.id=j.service_id and s.source='SYSTEM';
  end if;
  if preview='PLACE' and j.mode='ON_SITE' and private.is_open(j) then
    select p.name into coarse_place from private.job_points z join private.places p on p.id=z.place_id
      where z.job_id=j.id and p.market=j.market order by z.position limit 1;
  end if;
  return result||jsonb_strip_nulls(jsonb_build_object('title',public_title,
    'amount',j.price_minor,'basis',j.basis,'currency',j.currency,'byAgreement',j.price_mode='OFFERS','place',coarse_place));
end $function$;

CREATE OR REPLACE FUNCTION private.alert_row(e private.alert_events)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare total integer:=1; unseen integer:=case when e.read_at is null then 1 else 0 end;
begin
  if e.message_group is not null then
    select count(*),count(*) filter (where x.read_at is null) into total,unseen
      from private.alert_events x where x.recipient_id=e.recipient_id and x.message_group=e.message_group
        and (x.created_at,x.id)<=(e.created_at,e.id) and private.alert_visible(x);
  end if;
  return jsonb_build_object('id',e.id,'kind',e.kind,'read',unseen=0,'createdAt',e.created_at,
    'count',total,'unreadCount',unseen,'summary',private.alert_summary(e,'INBOX'));
end $function$;
