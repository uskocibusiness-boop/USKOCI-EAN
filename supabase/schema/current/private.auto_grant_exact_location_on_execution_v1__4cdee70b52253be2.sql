CREATE OR REPLACE FUNCTION private.auto_grant_exact_location_on_execution_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_need_id uuid;
  v_location jsonb;
begin
  if new.mode = 'REMOTE' or new.state <> 'CONFIRMED' then return new; end if;
  select a.need_id into v_need_id from public.agreements a
   where a.id = new.agreement_id and a.status = 'CONFIRMED';
  if not found then return new; end if;
  v_location := private.need_publication_location_readiness(v_need_id);
  -- A REMOTE task cannot silently become a physical Dogovor with no exact place.
  if v_location->>'mode' = 'REMOTE'
     or (v_location->>'complete')::boolean is distinct from true then
    raise exception 'LOCATION_INCOMPLETE' using errcode = '22023';
  end if;
  insert into public.access_grants (agreement_id, channel, granted_by_account_id, granted_to_account_id,
    status, granted_at, revoked_at, expires_at)
  select a.id, 'EXACT_LOCATION', a.requester_account_id, a.worker_account_id, 'GRANTED', statement_timestamp(), null, null
    from public.agreements a where a.id = new.agreement_id and a.status = 'CONFIRMED'
  on conflict (agreement_id, channel, granted_by_account_id, granted_to_account_id) do nothing;
  return new;
end;
$function$
