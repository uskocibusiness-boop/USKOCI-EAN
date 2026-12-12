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
DECLARE n public.needs; members integer;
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
 INSERT INTO private.dispatch_publications_v1(need_id,captured_revision,published_at)
 VALUES(n.id,n.revision,n.published_at);
 -- ONE statement snapshot spans every shared STABLE matcher dependency: saved
 -- services/modes/area, world, identity, opt-in, blocks and actual calendar.
 -- No per-batch mutable reread defines the original membership. No LIMIT,
 -- local/REMOTE preference, distance ordering, wave or business quota exists.
 INSERT INTO private.dispatch_publication_members_v1(need_id,worker_account_id,worker_profile_id)
 SELECT n.id,b.uid,b.pid FROM private.worker_need_fit_batch_v1(n.id,NULL) b WHERE b.dispatch_current;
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
