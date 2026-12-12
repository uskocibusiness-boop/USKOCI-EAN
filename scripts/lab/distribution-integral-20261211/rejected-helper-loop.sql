CREATE OR REPLACE FUNCTION private.dispatch_current_candidate_admitted_v2(nid uuid, pid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select exists (
    select 1
    from public.needs n
    join public.app_profiles p on p.id = pid
    left join public.worker_match_preferences pref on pref.worker_profile_id = p.id
    where n.id = nid
      and p.kind = 'WORKER'
      and p.profile_status = 'ACTIVE'
      and coalesce(pref.proactive_notifications, true) = true
      -- R09: old tasks stay discoverable; only a publication after the
      -- worker's immutable notification clock is proactively announced.
      and p.worker_dispatch_eligible_since is not null
      and n.published_at > p.worker_dispatch_eligible_since
      -- Final withdrawal is account/task scoped, not publication revision scoped.
      and (select r.status from public.marketplace_responses r
          where r.need_id = n.id and r.worker_account_id = p.account_id and r.status <> 'DRAFT'
          order by r.created_at desc, r.id desc limit 1) is distinct from 'WITHDRAWN'
      -- F20: a committed active or accepted offer already expresses interest in this
      -- exact publication. Account identity (not a possibly replaced profile)
      -- owns the suppression; Discovery/manual application stay unchanged.
      and not exists (
        select 1 from public.marketplace_responses r
        where r.need_id = n.id
          and r.worker_account_id = p.account_id
          and r.submitted_against_need_revision = n.revision
          and r.response_kind = 'OFFER'
          and r.status in ('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED'))
      -- MATCH-V1 (owner 2026-10-07): the ONE shared "Odgovara mi" rule: kind of work + area + time and the existing
      -- hard exceptions (own task, other world, identity, exclusions). Tools, vehicles, experience and the
      -- minimum fee are no longer conditions; licenses were retired by WPP01. The rule takes the ROW columns, never
      -- the bare parameters: a parameter-only call is a one-time filter that would run before the status filter above,
      -- for every draft or suspended profile the candidate loop visits.
      and private.worker_need_match_v1(n.id, p.id)
      and not exists (
        select 1 from public.opportunity_deliveries od
        where od.worker_account_id = p.account_id
          and od.need_id = n.id
          and od.need_revision = n.revision)
  );
$function$
;
REVOKE ALL ON FUNCTION private.dispatch_current_candidate_admitted_v2(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
-- SQL-M02. Original publication membership and current delivery eligibility
-- are different facts. This is part of the existing dispatch owner, not a
-- second matcher: membership uses the very same current eligibility routines.
CREATE TABLE private.dispatch_publications_v1 (
 need_id uuid PRIMARY KEY REFERENCES public.needs(id) ON DELETE CASCADE,
 captured_revision integer NOT NULL CHECK (captured_revision>0),
 published_at timestamptz NOT NULL,
 captured_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 member_count integer NOT NULL DEFAULT 0 CHECK(member_count>=0)
);
CREATE TABLE private.dispatch_publication_members_v1 (
 need_id uuid NOT NULL REFERENCES private.dispatch_publications_v1(need_id) ON DELETE CASCADE,
 worker_account_id uuid NOT NULL REFERENCES public.app_accounts(id) ON DELETE CASCADE,
 worker_profile_id uuid NOT NULL REFERENCES public.app_profiles(id) ON DELETE CASCADE,
 PRIMARY KEY(need_id,worker_account_id),
 UNIQUE(need_id,worker_profile_id)
);
CREATE INDEX dispatch_publication_members_account_v1 ON private.dispatch_publication_members_v1(worker_account_id,need_id);
ALTER TABLE private.dispatch_publications_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.dispatch_publication_members_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.dispatch_publications_v1,private.dispatch_publication_members_v1 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.capture_dispatch_publication_v1(nid uuid)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE n public.needs; cats uuid[]; place_only boolean; members integer;
BEGIN
 -- Needs are locked before dispatch rows throughout the existing owner. A
 -- publication and its audience commit together; a failed scan rolls both back.
 SELECT * INTO n FROM public.needs WHERE id=nid FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'NEED_NOT_FOUND' USING ERRCODE='P0002'; END IF;
 SELECT member_count INTO members FROM private.dispatch_publications_v1 WHERE need_id=nid;
 IF FOUND THEN RETURN members; END IF;
 IF n.status NOT IN ('PUBLISHED','SELECTION','ACTIVE') OR n.published_at IS NULL THEN
  RAISE EXCEPTION 'DISPATCH_PUBLICATION_NOT_READY' USING ERRCODE='55000'; END IF;
 IF private.taxonomy_need_scope_admitted_v2(n.id,'ON_SITE') IS NOT TRUE
  AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') IS NOT TRUE THEN
  RAISE EXCEPTION 'DISPATCH_PUBLICATION_NOT_CLASSIFIED' USING ERRCODE='55000'; END IF;
 cats:=private.need_service_path_categories_v1(n.id);
 place_only:=n.execution_location_mode IN ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
  AND n.approx_geog IS NOT NULL AND private.taxonomy_need_scope_admitted_v2(n.id,'REMOTE') IS NOT TRUE;
 INSERT INTO private.dispatch_publications_v1(need_id,captured_revision,published_at)
 VALUES(n.id,n.revision,n.published_at);
 -- ONE statement snapshot spans every shared STABLE matcher dependency: saved
 -- services/modes/area, world, identity, opt-in, blocks and actual calendar.
 -- No per-batch mutable reread defines the original membership. No LIMIT,
 -- local/REMOTE preference, distance ordering, wave or business quota exists.
 INSERT INTO private.dispatch_publication_members_v1(need_id,worker_account_id,worker_profile_id)
 SELECT n.id,p.account_id,p.id
 FROM public.app_profiles p
 LEFT JOIN public.worker_match_preferences pref ON pref.worker_profile_id=p.id
 WHERE p.kind='WORKER' AND p.profile_status='ACTIVE'
  AND (cats IS NULL OR EXISTS(SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1 m
    WHERE m.worker_account_id=p.account_id AND m.active AND m.category_id=ANY(cats)))
  AND (NOT place_only OR pref.approximate_geog IS NULL
    OR extensions.ST_DWithin(pref.approximate_geog,n.approx_geog,300000.0)
    OR jsonb_array_length(private.worker_saved_areas_v1(p.account_id))>0)
  AND private.dispatch_current_candidate_admitted_v2(n.id,p.id)
  AND coalesce((private.match_detail(n.id,p.id)->>'dispatchEligible')::boolean,false);
 GET DIAGNOSTICS members=ROW_COUNT;
 UPDATE private.dispatch_publications_v1 SET member_count=members WHERE need_id=n.id;
 RETURN members;
END $function$;
REVOKE ALL ON FUNCTION private.capture_dispatch_publication_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.dispatch_cheap_candidate_admitted(nid uuid,pid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 SELECT EXISTS(SELECT 1 FROM private.dispatch_publication_members_v1 m
  JOIN public.app_profiles p ON p.id=m.worker_profile_id AND p.account_id=m.worker_account_id
  WHERE m.need_id=nid AND m.worker_profile_id=pid)
  AND private.dispatch_current_candidate_admitted_v2(nid,pid);
$function$;

CREATE OR REPLACE FUNCTION private.dispatch_candidates_v2(nid uuid,p_limit integer)
RETURNS TABLE(pid uuid,uid uuid,detail jsonb)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE c record; d jsonb; got integer:=0; lo uuid; n public.needs;
BEGIN
 SELECT * INTO n FROM public.needs WHERE id=nid;
 IF NOT FOUND OR p_limit IS NULL OR p_limit<1 THEN RETURN; END IF;
 IF NOT EXISTS(SELECT 1 FROM private.dispatch_publications_v1 WHERE need_id=nid) THEN
  RAISE EXCEPTION 'DISPATCH_PUBLICATION_MEMBERSHIP_MISSING' USING ERRCODE='55000'; END IF;
 SELECT od.worker_profile_id INTO lo FROM public.opportunity_deliveries od
 WHERE od.need_id=n.id AND od.need_revision=n.revision ORDER BY od.worker_profile_id DESC LIMIT 1;
 FOR c IN
  SELECT m.worker_profile_id AS pid,m.worker_account_id AS uid
  FROM private.dispatch_publication_members_v1 m
  JOIN public.app_profiles p ON p.id=m.worker_profile_id AND p.account_id=m.worker_account_id
  WHERE m.need_id=n.id AND (lo IS NULL OR m.worker_profile_id>lo)
   AND NOT EXISTS(SELECT 1 FROM public.opportunity_deliveries od
     WHERE od.worker_account_id=m.worker_account_id AND od.need_id=n.id)
  ORDER BY m.worker_profile_id
 LOOP
  IF private.dispatch_cheap_candidate_admitted(n.id,c.pid) THEN
   d:=private.match_detail(n.id,c.pid);
   IF coalesce((d->>'dispatchEligible')::boolean,false) THEN
    pid:=c.pid;uid:=c.uid;detail:=d;RETURN NEXT;
    got:=got+1;EXIT WHEN got>=p_limit;
   END IF;
  END IF;
 END LOOP;
END $function$;

CREATE OR REPLACE FUNCTION private.enqueue_on_need_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if new.status in ('PUBLISHED','SELECTION') then
    if tg_op = 'INSERT'
       or old.status is distinct from new.status
       or old.revision is distinct from new.revision then
      perform private.capture_dispatch_publication_v1(new.id);
      perform private.enqueue_dispatch(new.id, statement_timestamp());
      -- Durable dispatch_schedule is serviced outside the publication transaction.
    end if;
  elsif tg_op = 'UPDATE' and old.status is distinct from new.status and new.status <> 'ACTIVE' then
    -- Dopuna 10 t.8: places filled (ACTIVE) do not cut a running distribution short; leaving the open lifecycle does.
    delete from private.dispatch_schedule where need_id = new.id;
  end if;
  return new;
end;
$function$
;
