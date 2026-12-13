-- Restore the captured LAB summary contract only after review; not a routine bootstrap.
begin;
do $guard$ begin
  if (select md5(prosrc) from pg_proc where oid='public.rpc_home_agreements_summary_v1()'::regprocedure)
    is distinct from 'c83f3cb57626ecc937e3ff01e658c1f7' then
    raise exception 'HOME_SUMMARY_ROLLBACK_PREIMAGE_DRIFT';
  end if;
  if private.closure_binding_v5() is not null or private.closure_erasure_binding_v5() is not null then
    raise exception 'HOME_SUMMARY_ROLLBACK_R10_BOUND';
  end if;
end $guard$;
CREATE OR REPLACE FUNCTION public.rpc_home_agreements_summary_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_uid uuid:=auth.uid();
  v_now timestamptz:=statement_timestamp();
  v_week_from timestamptz;
  v_week_to timestamptz;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING errcode='28000'; END IF;
  IF NOT public.rpc_storage_account_open() OR private.closure_account_restricted(v_uid) THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_OPEN' USING errcode='42501';
  END IF;
  v_week_from:=date_trunc('week',v_now AT TIME ZONE 'Europe/Belgrade') AT TIME ZONE 'Europe/Belgrade';
  v_week_to:=(date_trunc('week',v_now AT TIME ZONE 'Europe/Belgrade')+interval '1 week') AT TIME ZONE 'Europe/Belgrade';
  WITH facts AS MATERIALIZED (SELECT * FROM private.home_agreement_facts_v1()),
  active AS MATERIALIZED (SELECT * FROM facts WHERE state IN ('CONFIRMED','AWAITING_REQUESTER')),
  upcoming AS MATERIALIZED (SELECT * FROM active WHERE state='CONFIRMED' AND start_at IS NOT NULL
    AND CASE WHEN end_at IS NOT NULL THEN end_at>v_now ELSE start_at>=v_now END),
  featured AS (SELECT * FROM upcoming ORDER BY start_at,created_at DESC,id DESC LIMIT 1),
  prompts AS MATERIALIZED (
    SELECT a.*,CASE WHEN change_id IS NOT NULL THEN 'CHANGE' ELSE 'TERM' END AS reason,
      CASE WHEN change_id IS NOT NULL THEN 0 ELSE 1 END AS rank
    FROM active a WHERE change_id IS NOT NULL AND NOT change_mine
      OR state='CONFIRMED' AND terms_known AND start_at IS NULL AND change_id IS NULL
  ), preview AS (SELECT * FROM prompts ORDER BY rank,created_at DESC,id DESC LIMIT 4)
  SELECT jsonb_build_object('schemaVersion',1,'accountId',v_uid,'asOf',v_now,
    'counts',jsonb_build_object(
      'hasAny',EXISTS(SELECT 1 FROM public.agreements a WHERE v_uid IN(a.requester_account_id,a.worker_account_id)),
      'active',(SELECT count(*) FROM active),
      'upcoming',(SELECT count(*) FROM upcoming),
      'withoutExactTerm',(SELECT count(*) FROM active WHERE terms_known AND end_at IS NULL),
      'awaitingFinish',(SELECT count(*) FROM active WHERE state='CONFIRMED' AND end_at<=v_now),
      'remainingThisWeek',(SELECT count(*) FROM upcoming u WHERE u.end_at IS NOT NULL
        AND u.start_at<v_week_to AND u.end_at>v_week_from AND u.id<>(SELECT id FROM featured))),
    'next',(SELECT jsonb_build_object('id',id,'needId',need_id,'version',current_version,
      'title',title,'role',mine_role,'counterpartProfileId',counterpart_profile_id,'counterpartName',counterpart_name,
      'startAt',start_at,'endAt',end_at) FROM featured),
    'ratings',jsonb_build_object('due',(SELECT count(*) FROM facts WHERE rating_due),
      'agreementId',(SELECT CASE WHEN count(*)=1 THEN (array_agg(id))[1] END FROM facts WHERE rating_due)),
    'prompts',jsonb_build_object('total',(SELECT count(*) FROM prompts),
      'changes',(SELECT count(*) FROM prompts WHERE reason='CHANGE'),
      'terms',(SELECT count(*) FROM prompts WHERE reason='TERM'),
      'items',coalesce((SELECT jsonb_agg(jsonb_build_object('id',id,'needId',need_id,'version',current_version,
        'title',title,'reason',reason,'changeId',change_id,'createdAt',created_at)
        ORDER BY rank,created_at DESC,id DESC) FROM preview),'[]'::jsonb))) INTO v_result;
  RETURN v_result;
END;
$function$;

do $post$ begin
  if (select md5(prosrc) from pg_proc where oid='public.rpc_home_agreements_summary_v1()'::regprocedure)
    is distinct from '1debcf182b1a333a974fb2fd352672fb' then
    raise exception 'HOME_SUMMARY_ROLLBACK_POSTCHECK_FAILED';
  end if;
end $post$;
commit;
