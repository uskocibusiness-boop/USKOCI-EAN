-- STATUS: APPLIED on DEV 2026-12-05 (ledger 427->428). Postflight passed. Not PROD. WI-52 / F-173 (owner, 05.12.2026: „da“): expired in-app notifications are not counted as unread.
-- One change to public.rpc_list_inbox: the unread count ignores deliveries in state EXPIRED or past expires_at. The list itself,
-- its paging, titles and taskTitle are unchanged (an expired notification is still shown). ACL kept (CREATE OR REPLACE).
-- Not sealed by R10 (absent from the closure digest functions, checked on DEV 05.12). Not PROD.
-- Preimage md5 4897d93c094b6f6d3fe244e8cd0824cf (f173_inbox_dev_preimage_20261205.sql).
-- Expected post md5 e7566c311dfc6e7f6a6458f7ff162bda
DO $f173_preflight$
BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('public.rpc_list_inbox(text,integer,timestamp with time zone,uuid)'))) IS DISTINCT FROM '4897d93c094b6f6d3fe244e8cd0824cf'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_inbox(text,integer,timestamp with time zone,uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  THEN RAISE EXCEPTION 'F173_INBOX_PREIMAGE_DRIFT'; END IF;
END
$f173_preflight$;
CREATE OR REPLACE FUNCTION public.rpc_list_inbox(p_role text DEFAULT NULL::text, p_limit integer DEFAULT 30, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_items jsonb;
  v_unread bigint;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_role is not null and p_role not in ('REQUESTER','WORKER') then
    raise exception 'INVALID_ROLE' using errcode='22023'; end if;
  if p_limit is null or p_limit < 1 or p_limit > 100
     or (p_before_at is null) <> (p_before_id is null) then
    raise exception 'INVALID_PAGE' using errcode='22023'; end if;
  select count(*) into v_unread from public.user_activity_events e
    where e.recipient_user_id=v_uid and (p_role is null or e.recipient_role=p_role) and e.read_at is null
      -- F-173 (owner, 05.12.2026): an expired notification stays in the list but is no longer counted as unread.
      and exists(select 1 from public.notification_deliveries visible
        where visible.event_id=e.id and visible.recipient_user_id=v_uid
          and visible.channel='IN_APP' and visible.state not in ('SUPPRESSED','EXPIRED')
          and (visible.expires_at is null or visible.expires_at>statement_timestamp()));
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',q.id,'eventType',q.event_type,'role',q.recipient_role,'occurredAt',q.created_at,
    'readAt',q.read_at,'title',coalesce(d.title,'Novo obaveštenje'),
    'body',coalesce(d.body,'Otvori za trenutne informacije.'),
    'family',private.category_of_event(q.event_type),
    'taskTitle',t.task_title
  ) order by q.created_at desc,q.id desc),'[]'::jsonb) into v_items
  from (
    select e.id,e.event_type,e.recipient_role,e.created_at,e.read_at,e.entity_type,e.entity_id
    from public.user_activity_events e
    where e.recipient_user_id=v_uid and (p_role is null or e.recipient_role=p_role)
      and exists(select 1 from public.notification_deliveries visible
        where visible.event_id=e.id and visible.recipient_user_id=v_uid
          and visible.channel='IN_APP' and visible.state<>'SUPPRESSED')
      and (p_before_at is null or (e.created_at,e.id)<(p_before_at,p_before_id))
    order by e.created_at desc,e.id desc limit p_limit+1
  ) q
  left join lateral (
    select nd.title,nd.body from public.notification_deliveries nd
    where nd.event_id=q.id and nd.recipient_user_id=v_uid and nd.channel='IN_APP' and nd.state<>'SUPPRESSED'
    order by nd.created_at,nd.id limit 1
  ) d on true
  -- INBOX-NASLOV (owner 2026-10-08): taskTitle = the title of the task (need) the event is about, or null. NEED: that need;
  -- RESPONSE: the need of that application; AGREEMENT: the need of that Dogovor. Only for the requester of that need, the
  -- worker of that application, a party of that Dogovor or, for a NEED event, the worker it offered the task to
  -- (OPPORTUNITY_AVAILABLE: its body already names the task) or who applied to it. Null for every other entity kind, a missing
  -- row, a task an account closure erased (private.closure_redaction_patch_v5 writes 'Obrisan zadatak' and 'OBRISANO') and
  -- anyone without that right. The title only: no address, no other field. At most p_limit+1 rows reach this join: primary-key
  -- lookups, and for 'applied to it' one index range over the applications of that one task (marketplace_responses_need_idx).
  left join lateral (
    select x.title as task_title from (
      select n.title,n.category from public.needs n
      where q.entity_type='NEED' and n.id=q.entity_id
        and (n.requester_account_id=v_uid or q.event_type='OPPORTUNITY_AVAILABLE'
          or exists(select 1 from public.marketplace_responses mine where mine.need_id=n.id and mine.worker_account_id=v_uid))
      union all
      select n.title,n.category from public.marketplace_responses r join public.needs n on n.id=r.need_id
      where q.entity_type='RESPONSE' and r.id=q.entity_id and (r.worker_account_id=v_uid or n.requester_account_id=v_uid)
      union all
      select n.title,n.category from public.agreements a join public.needs n on n.id=a.need_id
      where q.entity_type='AGREEMENT' and a.id=q.entity_id and v_uid in (a.requester_account_id,a.worker_account_id)
    ) x
    where x.category<>'OBRISANO' and x.title<>'Obrisan zadatak'
    limit 1
  ) t on true;
  return jsonb_build_object('items',case when jsonb_array_length(v_items)>p_limit
      then v_items - p_limit else v_items end,
    'hasMore',jsonb_array_length(v_items)>p_limit,'unreadCount',v_unread,'asOf',statement_timestamp());
end
$function$;
DO $f173_postflight$
BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('public.rpc_list_inbox(text,integer,timestamp with time zone,uuid)'))) IS DISTINCT FROM 'e7566c311dfc6e7f6a6458f7ff162bda'
     OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure('public.rpc_list_inbox(text,integer,timestamp with time zone,uuid)')) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
  THEN RAISE EXCEPTION 'F173_INBOX_POSTFLIGHT'; END IF;
END
$f173_postflight$;
