-- Dopuna 9 t.18 (lab, synthetic, rolled back): a blocked pair is never offered the task and unblocking restores matching.
\set ON_ERROR_STOP on
begin;
create temp table pair as
 select n.id as need, n.requester_account_id as owner, p.id as pid, p.account_id as uid
 from public.needs n join auth.users x on x.id=n.requester_account_id
 join public.app_profiles p on p.kind='WORKER' and p.profile_status='ACTIVE'
 where x.email like '%@load.uskoci.invalid' and n.status='PUBLISHED' and private.worker_need_match_v1(n.id,p.id)
 limit 1;
do $s$ declare r record; f text[] := '{}'; before_c int; after_c int; begin
 select * into r from pair;
 if r.need is null then raise exception 'LAB_BLOCK_NO_MATCHING_PAIR'; end if;
 select count(*) into before_c from private.candidate_profile_ids_v1b(r.need, 100000, null) c where c.worker_profile_id=r.pid;
 -- the worker blocks the owner (the other direction is checked below)
 insert into private.account_blocks(blocker_account_id, blocked_account_id, active, revision, last_blocked_at) values (r.uid, r.owner, true, 1, now());
 if private.worker_need_match_v1(r.need, r.pid) then f := f||'match while worker blocks owner'::text; end if;
 if (private.worker_need_fit_v1(r.need, r.pid, true)->'hard') ? 'ACCOUNT_BLOCKED' is not true then f := f||'no ACCOUNT_BLOCKED reason'::text; end if;
 select count(*) into after_c from private.candidate_profile_ids_v1b(r.need, 100000, null) c where c.worker_profile_id=r.pid;
 if before_c <> 1 or after_c <> 0 then f := f||format('candidate %s->%s', before_c, after_c); end if;
 update private.account_blocks set active=false where blocker_account_id=r.uid and blocked_account_id=r.owner;
 if not private.worker_need_match_v1(r.need, r.pid) then f := f||'no match after unblock'::text; end if;
 -- the owner blocks the worker
 insert into private.account_blocks(blocker_account_id, blocked_account_id, active, revision, last_blocked_at) values (r.owner, r.uid, true, 1, now());
 if private.worker_need_match_v1(r.need, r.pid) then f := f||'match while owner blocks worker'::text; end if;
 if cardinality(f) > 0 then raise exception 'LAB_BLOCK_MATCHING_FAIL %', f; end if;
 raise notice 'LAB_BLOCK_MATCHING_PASS 5/5';
end $s$;
rollback;
