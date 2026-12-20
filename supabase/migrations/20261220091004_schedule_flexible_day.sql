-- A flexible request that fits one local day can supply a date hint.
-- Never turn that hint into an appointment or a shared calendar mark.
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
    'flexibleDate',case when g.state<>'CANCELLED' and j.time_kind='FLEXIBLE'
      and v->>'restricted'='false' and v#>>'{task,restricted}'='false'
      and isfinite(j.starts_at) and isfinite(j.ends_at) and j.starts_at<j.ends_at
      and (j.starts_at at time zone j.zone)::date=((j.ends_at-interval '1 microsecond') at time zone j.zone)::date
      then (j.starts_at at time zone j.zone)::date end,
    'entry',case when e.user_id=actor and e.agreement_id=g.id then jsonb_build_object(
      'id',e.id,'version',e.version,'date',e.local_date,'note',e.note,
      'startsAt',e.starts_at,'endsAt',e.ends_at,'remindAt',e.remind_at,
      'processedAt',e.processed_at,'notifiedAt',e.notified_at) end);
end $$;
