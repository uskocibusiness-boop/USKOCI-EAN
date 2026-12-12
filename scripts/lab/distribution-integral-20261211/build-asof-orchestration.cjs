'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const here=__dirname,preimages=JSON.parse(fs.readFileSync(path.join(here,'lab-preimages.json'),'utf8')).functions;
const get=name=>preimages.find(f=>f.name===name).definition.trim().replace(/;$/,'')+';';
const exact=(s,old,replacement)=>{assert.equal(s.split(old).length-1,1,'Exact source preimage: '+old.slice(0,70));return s.replace(old,replacement);};
let cheap=get('dispatch_cheap_candidate_admitted');
cheap=exact(cheap,`      -- R09: old tasks stay discoverable; only a publication after the
      -- worker's immutable notification clock is proactively announced.
      and p.worker_dispatch_eligible_since is not null
      and n.published_at > p.worker_dispatch_eligible_since`,
 `      -- Factual original membership now owns the publication boundary. A later
      -- current recheck cannot veto a worker merely because the RPC's earlier
      -- statement_timestamp preceded activation before the actual witness.
      and exists(select 1 from private.dispatch_publication_members_v1 m
       where m.need_id=n.id and m.worker_account_id=p.account_id and m.worker_profile_id=p.id)`);
let enqueue=get('enqueue_dispatch');
enqueue=exact(enqueue,'   where not exists (select 1 from public.dispatch_rounds',
 `   where exists(select 1 from private.dispatch_publications_v1 p where p.need_id=p_need_id
    and p.distribution_completed_at is null and p.stopped_at is null)
    and not exists (select 1 from public.dispatch_rounds`);
let trigger=get('enqueue_on_need_change');
trigger=exact(trigger,"  if new.status in ('PUBLISHED','SELECTION') then",`  if new.remaining_search_closed_at is not null then
    perform private.stop_dispatch_publication_v1(new.id,'REMAINING_SEARCH_CLOSED');
    delete from private.dispatch_schedule where need_id=new.id;
    return new;
  end if;
  if new.status in ('PUBLISHED','SELECTION') then`);
trigger=exact(trigger,'      perform private.enqueue_dispatch(new.id, statement_timestamp());',
 `      if tg_op='INSERT' or (old.status='DRAFT' and new.status='PUBLISHED') then
        perform private.capture_dispatch_publication_v1(new.id);
      end if;
      perform private.enqueue_dispatch(new.id, statement_timestamp());`);
trigger=exact(trigger,'    delete from private.dispatch_schedule where need_id = new.id;',
 `    perform private.stop_dispatch_publication_v1(new.id,'NEED_'||new.status);
    delete from private.dispatch_schedule where need_id = new.id;`);
let wave=get('dispatch_next_wave');
wave=exact(wave,'  valid_until timestamptz; selected integer; remaining integer; more boolean;',
 '  valid_until timestamptz; selected integer; remaining integer; more boolean; scan jsonb; publication private.dispatch_publications_v1; recorded_delivery uuid;');
wave=exact(wave,"  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;",
 `  if not found then raise exception using errcode='P0002', message='NEED_NOT_FOUND'; end if;
  select * into publication from private.dispatch_publications_v1 where need_id=n.id for update;
  if not found then return jsonb_build_object('status','STOPPED','reason','ORIGINAL_PUBLICATION_WITNESS_MISSING','inserted',0);end if;
  if publication.distribution_completed_at is not null or publication.stopped_at is not null then
    return jsonb_build_object('status','COMPLETE','reason','DISTRIBUTION_COMPLETE','inserted',0,'authoritative',true);
  end if;`);
for(const reason of ['NEED_NOT_OPEN','REMAINING_SEARCH_CLOSED','SEARCH_WINDOW_CLOSED']){
 wave=exact(wave,`    return jsonb_build_object('status','STOPPED','reason','${reason}','inserted',0);`,
  `    perform private.stop_dispatch_publication_v1(n.id,'${reason}');
    return jsonb_build_object('status','STOPPED','reason','${reason}','inserted',0);`);
}
wave=exact(wave,'  lim := budget - used;','  lim := budget - used;\n  scan := private.prepare_dispatch_audience_chunk_v1(n.id,lim);');
wave=exact(wave,'  more := inserted >= lim;',`  more := coalesce((scan->>'more')::boolean,false) or exists(
    select 1 from private.dispatch_publication_members_v1 m where m.need_id=n.id and m.delivery_checked_at is null);`);
wave=exact(wave,"    update public.dispatch_rounds set status = 'STOPPED', stop_reason = 'NO_ELIGIBLE_CANDIDATES' where id = roundid;",
 `    update public.dispatch_rounds set status = 'STOPPED', stop_reason =
      case when more then 'NO_CURRENT_RECIPIENTS_IN_TECHNICAL_CHUNK' else 'NO_ELIGIBLE_CANDIDATES' end where id = roundid;`);
wave=exact(wave,'  if not more then\n    -- The publication',
 `  if not more then
    update private.dispatch_publications_v1 set distribution_completed_at=clock_timestamp() where need_id=n.id;
    -- The publication`);
wave=exact(wave,"    'round', roundno, 'inserted', inserted, 'chunkLimit', lim,",
 "    'round', roundno, 'inserted', inserted, 'chunkLimit', lim,'audienceScan',scan,");
wave=exact(wave,'      on conflict do nothing;','      on conflict do nothing returning id into recorded_delivery;');
wave=exact(wave,'        p_expires_at => valid_until);\n    end if;',
 `        p_expires_at => valid_until);
      update private.dispatch_publication_members_v1 set delivery_checked_at=clock_timestamp(),delivery_outcome='DELIVERED',
        delivery_reason_codes=array(select jsonb_array_elements_text(coalesce(d->'reasonCodes','[]'::jsonb))),delivery_id=recorded_delivery
        where need_id=n.id and worker_account_id=c.uid;
    else
      select od.id into recorded_delivery from public.opportunity_deliveries od where od.need_id=n.id and od.worker_account_id=c.uid
        order by od.id limit 1;
      if not found then raise exception 'DISPATCH_DELIVERY_CONFLICT_UNEXPLAINED';end if;
      update private.dispatch_publication_members_v1 set delivery_checked_at=clock_timestamp(),delivery_outcome='DEDUPLICATED',
        delivery_reason_codes='{}',delivery_id=recorded_delivery where need_id=n.id and worker_account_id=c.uid;
    end if;`);
const sql=`-- Existing queue/dispatcher continuation. No profile-change writer enqueues
-- old tasks. Original audience work and deliveries run only in background.
CREATE FUNCTION private.stop_dispatch_publication_v1(p_need_id uuid,p_reason text) RETURNS void
 LANGUAGE sql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ UPDATE private.dispatch_publications_v1 SET stopped_at=coalesce(stopped_at,clock_timestamp()),
 stop_reason=coalesce(stop_reason,p_reason),task_inputs=NULL WHERE need_id=p_need_id
 AND distribution_completed_at IS NULL $fn$;
REVOKE ALL ON FUNCTION private.stop_dispatch_publication_v1(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

${cheap}
${enqueue}
${trigger}

CREATE OR REPLACE FUNCTION private.dispatch_candidates_v2(nid uuid,p_limit integer)
 RETURNS TABLE(pid uuid,uid uuid,detail jsonb) LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$ DECLARE c record;d jsonb;reasons text[];recorded_delivery uuid;owner_id uuid;revision integer;
BEGIN
 IF p_limit IS NULL OR p_limit<1 THEN RETURN; END IF;
 SELECT n.requester_account_id,n.revision INTO owner_id,revision FROM public.needs n WHERE n.id=nid;
 -- This private owner has exactly one caller, dispatch_next_wave, which holds
 -- the Need lock. Checked markers and emitted deliveries share its transaction;
 -- a crash rolls both back. Failed current relevance is checked once, so a later
 -- profile change neither adds recipients nor keeps rescanning earlier rows.
 FOR c IN SELECT m.worker_profile_id pid,m.worker_account_id uid
  FROM private.dispatch_publication_members_v1 m WHERE m.need_id=nid AND m.delivery_checked_at IS NULL
  ORDER BY m.worker_profile_id LIMIT p_limit LOOP
  SELECT od.id INTO recorded_delivery FROM public.opportunity_deliveries od
   WHERE od.need_id=nid AND od.worker_account_id=c.uid ORDER BY od.id LIMIT 1;
  IF FOUND THEN
   UPDATE private.dispatch_publication_members_v1 SET delivery_checked_at=clock_timestamp(),delivery_outcome='DEDUPLICATED',
    delivery_reason_codes='{}',delivery_id=recorded_delivery WHERE need_id=nid AND worker_account_id=c.uid;
   CONTINUE;
  END IF;
  IF NOT EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.id=c.pid AND p.account_id=c.uid) THEN
   reasons:=ARRAY['WORKER_PROFILE_NOT_FOUND'];
  ELSE
   d:=private.match_detail(nid,c.pid);
   IF private.dispatch_cheap_candidate_admitted(nid,c.pid) AND coalesce((d->>'dispatchEligible')::boolean,false) THEN
    -- dispatch_next_wave records DELIVERED only after insert+emit succeeds.
    pid:=c.pid;uid:=c.uid;detail:=d;RETURN NEXT;CONTINUE;
   END IF;
   reasons:=ARRAY(SELECT DISTINCT r FROM jsonb_array_elements_text(coalesce(d->'hardBlockers','[]'::jsonb)||coalesce(d->'dispatchBlockers','[]'::jsonb)) r ORDER BY r);
   IF private.safety_pair_blocked(owner_id,c.uid) THEN reasons:=array_append(reasons,'ACCOUNT_BLOCKED');END IF;
   -- Existing push_suppression uses this same reason for active offers and
   -- final withdrawals; preserve that vocabulary instead of inventing one.
   IF (SELECT r.status FROM public.marketplace_responses r WHERE r.need_id=nid AND r.worker_account_id=c.uid AND r.status<>'DRAFT'
      ORDER BY r.created_at DESC,r.id DESC LIMIT 1)='WITHDRAWN'
    OR EXISTS(SELECT 1 FROM public.marketplace_responses r WHERE r.need_id=nid AND r.worker_account_id=c.uid
     AND r.submitted_against_need_revision=revision AND r.response_kind='OFFER' AND r.status IN('SUBMITTED','DELIVERED','VIEWED','SHORTLISTED','SELECTED'))
   THEN reasons:=array_append(reasons,'ALREADY_RESPONDED');END IF;
   IF cardinality(reasons)=0 THEN RAISE EXCEPTION 'DISPATCH_REFUSAL_REASON_UNACCOUNTED';END IF;
  END IF;
  UPDATE private.dispatch_publication_members_v1 SET delivery_checked_at=clock_timestamp(),delivery_outcome='CURRENTLY_REFUSED',
   delivery_reason_codes=reasons WHERE need_id=nid AND worker_account_id=c.uid;
 END LOOP;
END $fn$;

${wave}
-- Closure's guarded early return remains the original owner's first branch.
-- Explict remaining-search closure now also terminates pending factual work.
DROP TRIGGER needs_enqueue_dispatch ON public.needs;
CREATE TRIGGER needs_enqueue_dispatch AFTER INSERT OR UPDATE OF status,revision,remaining_search_closed_at ON public.needs
 FOR EACH ROW EXECUTE FUNCTION private.enqueue_on_need_change();
`;
fs.writeFileSync(path.join(here,'asof-orchestration.sql'),sql);
console.log('Generated existing queue integration with factual membership and complete technical scan continuation.');
