-- Start from the same access-controlled view as the agreement. Keep exact
-- addresses, media, negotiation history and private notes of others out.
create or replace function private.schedule_item(actor uuid,g private.agreements,j private.jobs,e private.schedule_entries)
returns jsonb language plpgsql stable set search_path = '' as $$
declare
  v jsonb:=private.agreement_view(actor,g,j);
  fixed boolean:=g.state<>'CANCELLED' and j.time_kind='FIXED_WINDOW' and g.starts_at<g.ends_at;
begin
  return jsonb_build_object('id',g.id,'version',g.version,'state',g.state,'owner',v->'owner',
    'restricted',v->'restricted','title',v#>>'{task,title}','person',v#>>'{person,name}','zone',j.zone,
    'avatarId',v#>>'{person,avatarId}','mode',v#>>'{task,mode}',
    'placeId',v#>>'{task,places,0,placeId}','placeName',v#>>'{task,places,0,name}',
    'amount',v->'amount','currency',v->'currency','basis',v->'basis','covers',v->'covers',
    'startsAt',case when fixed then g.starts_at end,'endsAt',case when fixed then g.ends_at end,
    'entry',case when e.user_id=actor and e.agreement_id=g.id then jsonb_build_object(
      'id',e.id,'version',e.version,'date',e.local_date,'note',e.note,
      'startsAt',e.starts_at,'endsAt',e.ends_at,'remindAt',e.remind_at,
      'processedAt',e.processed_at,'notifiedAt',e.notified_at) end);
end $$;

create or replace function private.read_schedule(actor uuid,op text,body jsonb) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  chosen date;
  scope text:=coalesce(body->>'scope','DAY');
  cutoff timestamptz:=(body->>'after')::timestamptz;
  last_id uuid:=(body->>'afterId')::uuid;
  page integer:=greatest(1,least(25,coalesce((body->>'limit')::integer,25)));
  answer jsonb;
begin
  if op='schedule.get' then
    select private.schedule_item(actor,g,j,e) into answer from private.agreements g
      join private.jobs j on j.id=g.job_id
      left join private.schedule_entries e on e.agreement_id=g.id and e.user_id=actor
      where g.id=(body->>'agreementId')::uuid and actor in (g.owner_id,g.worker_id);
    if not found then perform private.fail('UNAVAILABLE'); end if;
    return answer;
  end if;
  if op='schedule.days' or (op='schedule.list' and scope='DAY') then
    if coalesce(body->>'date','') !~ '^[1-9][0-9]{3}-[0-9]{2}-[0-9]{2}$'
      then perform private.fail('INVALID_INPUT'); end if;
    chosen:=(body->>'date')::date;
  end if;
  if op='schedule.days' then
    -- Six full weeks fit every Gregorian calendar month. Return counts only.
    return (with windows as materialized (
        select w.*,g.owner_id=actor as mine from private.schedule_windows(actor) w
          join private.agreements g on g.id=w.agreement_id),
      days as (select chosen+n d from generate_series(0,41) n),
      marks as (
        select d,count(*) filter(where fixed_days @> d) fixed,
          count(*) filter(where personal_days @> d) personal,
          count(*) filter(where mine) owners,count(*) filter(where not mine) workers
        from windows w join days on fixed_days @> d or personal_days @> d group by d)
      select jsonb_build_object('days',coalesce((select jsonb_object_agg(to_char(d,'YYYY-MM-DD'),
        jsonb_build_object('fixed',fixed,'personal',personal,'owner',owners,'worker',workers)) from marks),'{}'),
        'flexible',(select count(*) from windows where current_agreement and fixed_days is null)));
  elsif op='schedule.list' then
    if scope not in ('DAY','FLEXIBLE','ACTIVE') or (cutoff is null)<>(last_id is null)
      then perform private.fail('INVALID_INPUT'); end if;
    return (with candidates as (
        select w.agreement_id,case when scope='DAY' then
          least(case when w.fixed_days @> chosen then w.fixed_at end,
                case when w.personal_days @> chosen then w.personal_at end)
          else w.agreed_at end sorted
        from private.schedule_windows(actor) w
        where case scope when 'DAY' then w.fixed_days @> chosen or w.personal_days @> chosen
          when 'FLEXIBLE' then w.current_agreement and w.fixed_days is null
          else w.current_agreement end),
      part as (select * from candidates where cutoff is null or (sorted,agreement_id)>(cutoff,last_id)
        order by sorted,agreement_id limit page)
      select coalesce(jsonb_agg(private.schedule_item(actor,g,j,e)||jsonb_build_object('cursor',p.sorted)
        order by p.sorted,p.agreement_id),'[]')
      from part p join private.agreements g on g.id=p.agreement_id
        join private.jobs j on j.id=g.job_id
        left join private.schedule_entries e on e.agreement_id=g.id and e.user_id=actor);
  end if;
  perform private.fail('UNKNOWN_OPERATION');
end $$;
