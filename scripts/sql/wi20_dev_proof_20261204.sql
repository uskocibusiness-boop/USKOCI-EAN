-- WI-20 rolled-back DEV proof (each block ends in RAISE EXCEPTION, so nothing persists). Run 2026-12-04 on DEV only.
-- Pre-apply (preimage, condition replaced in-transaction by IF true THEN):
--   {"now":4,"switchOff_preimage":4,"switchOff_candidate":4,"switchOn_candidate":4}  -> DEV candidate set unchanged.
-- Post-apply (migration 20261204110401):
--   {"switchOff_pairs":4,"worker_pairs_before":4,"worker_pairs_after_removing_all_services":0,
--    "profile_status":"ACTIVE","agreements_before":0,"agreements_after":0}
-- Readback after: control enabled=true, 13 active confirmed modes, 4 pairs (no residue).
DO $p$ DECLARE r jsonb := '{}'; w uuid; a int; b int; c int; ag0 int; ag1 int; st text;
 q text := $q$SELECT count(*) FROM public.needs n CROSS JOIN public.app_profiles p WHERE n.status in ('PUBLISHED','SELECTION') AND p.kind='WORKER' AND private.worker_need_match_v1(n.id,p.id)$q$;
BEGIN
 UPDATE private.taxonomy_match_scope_control_v1 SET enabled=false WHERE singleton;
 EXECUTE q INTO a; r := r || jsonb_build_object('switchOff_pairs',a);
 UPDATE private.taxonomy_match_scope_control_v1 SET enabled=true WHERE singleton;
 SELECT p.account_id INTO w FROM public.needs n CROSS JOIN public.app_profiles p WHERE n.status in ('PUBLISHED','SELECTION') AND p.kind='WORKER' AND private.worker_need_match_v1(n.id,p.id) LIMIT 1;
 SELECT count(*) INTO b FROM public.needs n JOIN public.app_profiles p ON p.account_id=w AND p.kind='WORKER' WHERE n.status in ('PUBLISHED','SELECTION') AND private.worker_need_match_v1(n.id,p.id);
 SELECT count(*) INTO ag0 FROM public.agreements WHERE worker_account_id=w OR requester_account_id=w;
 UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=false WHERE worker_account_id=w;
 SELECT count(*) INTO c FROM public.needs n JOIN public.app_profiles p ON p.account_id=w AND p.kind='WORKER' WHERE n.status in ('PUBLISHED','SELECTION') AND private.worker_need_match_v1(n.id,p.id);
 SELECT count(*) INTO ag1 FROM public.agreements WHERE worker_account_id=w OR requester_account_id=w;
 SELECT profile_status INTO st FROM public.app_profiles WHERE account_id=w AND kind='WORKER';
 r := r || jsonb_build_object('worker_pairs_before',b,'worker_pairs_after_removing_all_services',c,'profile_status',st,'agreements_before',ag0,'agreements_after',ag1);
 RAISE EXCEPTION 'WI20_POST_PROOF %', r;
END $p$;
