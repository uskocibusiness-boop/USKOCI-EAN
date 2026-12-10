CREATE OR REPLACE FUNCTION private.agreement_terms_current_v1(p_agreement_id uuid, p_expected_terms_version integer)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare
  uid uuid:=auth.uid();
  v_need_id uuid;
  a public.agreements%rowtype;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_expected_terms_version is null or p_expected_terms_version < 1 then
    raise exception 'EXPECTED_TERMS_VERSION_REQUIRED' using errcode='22023';
  end if;
  select ag.need_id into v_need_id from public.agreements ag where ag.id=p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  -- The writers' own lock order: Need first, then the Agreement. The writer re-locks the same rows in this transaction.
  perform 1 from public.needs nd where nd.id=v_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  select * into a from public.agreements ag where ag.id=p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  -- A non-party learns nothing about the version; the writer gives its own refusal.
  if uid<>a.requester_account_id and uid<>a.worker_account_id then return; end if;
  -- A settled Dogovor: the writer's exact replay (or its own refusal) answers, whatever version was shown.
  if a.status in ('CANCELLED','COMPLETED') then return; end if;
  if a.current_version<>p_expected_terms_version then
    raise exception 'STALE_REVIEW_REQUIRED' using errcode='P0001', detail=a.current_version::text;
  end if;
end;
$function$
