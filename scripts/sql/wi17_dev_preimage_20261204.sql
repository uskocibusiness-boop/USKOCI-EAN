-- WI-02 / WI-17: read-only DEV preimage snapshot (leqcwgzvjsxugfgzdmth, SELECT pg_get_functiondef, 2026-12-04).
-- Each segment is byte-exact; md5(segment) = md5(pg_get_functiondef(oid)) on DEV. Not a migration; never apply.

-- WI17_PREIMAGE_START private.auto_grant_exact_location_on_agreement() md5=50831f50fcdb1412f339c8edc3807993
CREATE OR REPLACE FUNCTION private.auto_grant_exact_location_on_agreement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
begin
  if new.status in ('CONFIRMED', 'AWAITING_REQUESTER') then
    insert into public.access_grants (
      agreement_id,
      channel,
      granted_by_account_id,
      granted_to_account_id,
      status,
      granted_at,
      revoked_at,
      expires_at
    )
    select
      new.id,
      'EXACT_LOCATION',
      new.requester_account_id,
      new.worker_account_id,
      'GRANTED',
      statement_timestamp(),
      null,
      null
    from public.needs n
    join public.need_sensitive ns on ns.need_id = n.id
    where n.id = new.need_id
      and n.execution_location_mode is distinct from 'REMOTE'
      and (ns.exact_address is not null or ns.resolved_location is not null or ns.exact_lat is not null)
    on conflict (agreement_id, channel, granted_by_account_id, granted_to_account_id)
    do nothing;
  end if;
  return new;
end;
$function$
-- WI17_PREIMAGE_END private.auto_grant_exact_location_on_agreement()

-- WI17_PREIMAGE_START private.need_publication_location_readiness(uuid) md5=d9d83a07850f5b9ea02537bfa81d5450
CREATE OR REPLACE FUNCTION private.need_publication_location_readiness(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs; s public.need_sensitive; geo jsonb; slots text[]:='{}'; missing text[]:='{}'; k text; i integer; valid boolean;
begin
  select * into n from public.needs where id=p_need_id;
  select * into s from public.need_sensitive where need_id=p_need_id;
  select public_topology into geo from public.need_geography where need_id=p_need_id;
  begin geo:=private.normalize_task_geography(geo);
  exception when data_exception then geo:=null; end;
  if geo is null or geo->>'mode' is distinct from n.execution_location_mode then
    return jsonb_build_object('mode',coalesce(n.execution_location_mode,'STATIONARY'),'complete',false,'missingSlots','[]'::jsonb);
  end if;
  if geo->>'mode'='REMOTE' then
    return jsonb_build_object('mode','REMOTE','complete',s.resolved_location is null and s.exact_lat is null and s.exact_lng is null
      and nullif(btrim(s.exact_address),'') is null and nullif(btrim(s.access_notes),'') is null
      and n.approximate_lat is null and n.approximate_lng is null
      and coalesce(n.approximate_city,'')='' and coalesce(n.approximate_area,'')='','missingSlots','[]'::jsonb);
  end if;
  if geo ? 'start' then slots:=array_append(slots,'start'); end if;
  for i in 0..coalesce(jsonb_array_length(geo->'waypoints'),0)-1 loop slots:=array_append(slots,'waypoints/'||i::text); end loop;
  if geo ? 'end' then slots:=array_append(slots,'end'); end if;
  if geo ? 'serviceArea' then slots:=array_append(slots,'serviceArea'); end if;
  valid:=s.resolved_location is not null and private.resolved_location_record_valid(s.resolved_location,n.task_country_code,geo,s.exact_address,n.requester_account_id);
  foreach k in array slots loop
    if not coalesce(valid,false) or not exists(select 1 from jsonb_array_elements(s.resolved_location#>'{value,points}') p where p->>'slot'=k) then
      missing:=array_append(missing,k);
    end if;
  end loop;
  return jsonb_build_object('mode',geo->>'mode','complete',coalesce(valid,false) and cardinality(slots)>0 and cardinality(missing)=0,'missingSlots',to_jsonb(missing));
end;
$function$
-- WI17_PREIMAGE_END private.need_publication_location_readiness(uuid)

-- WI17_PREIMAGE_START public.rpc_reveal_contact(uuid,text) md5=ae9d49ea98da98e5eec1ceeab2b66741
CREATE OR REPLACE FUNCTION public.rpc_reveal_contact(p_agreement_id uuid, p_channel text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid := auth.uid(); a public.agreements; g public.access_grants;
  v_owner uuid; v_phone text; s public.need_sensitive;
begin
  if u is null then raise exception using errcode='42501', message='AUTH_REQUIRED'; end if;
  if p_channel is null or p_channel not in ('PHONE','EXACT_LOCATION') then
    raise exception using errcode='22023', message='UNSUPPORTED_CHANNEL';
  end if;
  -- Phone numbers are never revealed, whatever an older grant says.
  if p_channel = 'PHONE' then
    raise exception using errcode='42501', message='PHONE_SHARING_DISABLED';
  end if;

  select * into a from public.agreements where id = p_agreement_id;
  if not found then raise exception using errcode='P0002', message='AGREEMENT_NOT_FOUND'; end if;
  if u not in (a.requester_account_id, a.worker_account_id) then
    raise exception using errcode='42501', message='NOT_PARTY';
  end if;
  -- Dozvola zivi samo dok Dogovor zivi.
  if a.status <> 'CONFIRMED' then
    raise exception using errcode='42501', message='AGREEMENT_NOT_ACTIVE';
  end if;

  select * into g from public.access_grants
   where agreement_id = p_agreement_id and channel = p_channel
     and granted_to_account_id = u and status = 'GRANTED'
     and (expires_at is null or expires_at > statement_timestamp())
   limit 1;
  if not found then raise exception using errcode='42501', message='NO_ACTIVE_GRANT'; end if;

  if not private.safety_grant_valid(g.granted_by_account_id,g.granted_to_account_id,g.granted_at) then
    raise exception 'NO_ACTIVE_GRANT' using errcode='42501';
  end if;
  if not private.grant_is_ownable(p_agreement_id, p_channel, g.granted_by_account_id) then
    raise exception using errcode='42501', message='GRANT_NOT_FROM_DATA_OWNER';
  end if;
  if not private.grant_counterparty_ok(p_agreement_id, g.granted_by_account_id, u) then
    raise exception using errcode='42501', message='GRANT_NOT_TO_COUNTERPARTY';
  end if;

  if p_channel = 'PHONE' then
    v_owner := g.granted_by_account_id;
    select nullif(btrim(acc.phone),'') into v_phone from public.app_accounts acc where acc.id = v_owner;
    return jsonb_build_object('channel','PHONE','agreementId',a.id,'ownerAccountId',v_owner,
      'phone',v_phone,'grantedAt',g.granted_at,'expiresAt',g.expires_at,'authoritative',true);
  end if;

  select * into s from public.need_sensitive where need_id = a.need_id;
  if not found then raise exception using errcode='P0002', message='LOCATION_NOT_SET'; end if;
  if s.resolved_location is not null and not exists (
    select 1 from public.needs n join public.need_geography geo on geo.need_id=n.id where n.id=a.need_id
      and private.resolved_location_record_valid(s.resolved_location,n.task_country_code,geo.public_topology,s.exact_address,n.requester_account_id)
  ) then raise exception 'LOCATION_BINDING_CHANGED' using errcode='22023'; end if;
  return jsonb_build_object('channel','EXACT_LOCATION','agreementId',a.id,
    'needId',a.need_id,'needRevision',(select revision from public.needs where id=a.need_id),
    'grantId',g.id,'ownerAccountId',g.granted_by_account_id,'resolvedLocation',s.resolved_location,
    'exactAddress',s.exact_address,'accessNotes',s.access_notes,
    'exactLat',s.exact_lat,'exactLng',s.exact_lng,
    'grantedAt',g.granted_at,'expiresAt',g.expires_at,'authoritative',true);
end;
$function$
-- WI17_PREIMAGE_END public.rpc_reveal_contact(uuid,text)

-- WI17_PREIMAGE_START public.rpc_set_contact_grant(uuid,text,boolean) md5=3e0b5265871f951bf32e801c88d7e454
CREATE OR REPLACE FUNCTION public.rpc_set_contact_grant(p_agreement_id uuid, p_channel text, p_granted boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_agreement public.agreements%rowtype;
  v_to uuid;
  v_grant_id uuid;
  v_phone text;
  v_address text;
begin
  if v_uid is null then
    raise exception 'AUTH_REQUIRED' using errcode = '28000';
  end if;
  if p_channel not in ('PHONE', 'EXACT_LOCATION') then
    raise exception 'UNSUPPORTED_CHANNEL' using errcode = '22023';
  end if;
  if p_granted is null then
    raise exception 'GRANT_DECISION_REQUIRED' using errcode = '22004';
  end if;
  -- Phone numbers are never shared (messages stay in the app); revoking an older PHONE grant remains possible.
  if p_channel = 'PHONE' and p_granted then
    raise exception 'PHONE_SHARING_DISABLED' using errcode = '42501';
  end if;

  select *
    into v_agreement
    from public.agreements
   where id = p_agreement_id
   for update;

  if not found then
    raise exception 'AGREEMENT_NOT_FOUND' using errcode = 'P0002';
  end if;
  if v_uid not in (v_agreement.requester_account_id, v_agreement.worker_account_id) then
    raise exception 'NOT_PARTY' using errcode = '42501';
  end if;

  v_to := case
            when v_uid = v_agreement.requester_account_id then v_agreement.worker_account_id
            else v_agreement.requester_account_id
          end;

  -- Revocation is deliberately allowed after cancellation/completion so a
  -- user can always close their own grant. New grants require a live agreement.
  if p_granted and v_agreement.status <> 'CONFIRMED' then
    raise exception 'AGREEMENT_NOT_ACTIVE' using errcode = 'P0001', detail = v_agreement.status;
  end if;

  if p_channel = 'PHONE' and p_granted then
    select nullif(btrim(a.phone), '')
      into v_phone
      from public.app_accounts a
     where a.id = v_uid;
    if v_phone is null then
      raise exception 'PHONE_NOT_SET' using errcode = 'P0001';
    end if;
  end if;

  -- Exact Need location belongs to the requester. A worker cannot grant a
  -- requester's address back to them or to anyone else.
  if p_channel = 'EXACT_LOCATION' then
    if v_uid <> v_agreement.requester_account_id then
      raise exception 'NOT_LOCATION_OWNER' using errcode = '42501';
    end if;
    if p_granted then
      select nullif(btrim(s.exact_address), '')
        into v_address
        from public.need_sensitive s
       where s.need_id = v_agreement.need_id;
      if v_address is null and not exists (
        select 1 from public.need_sensitive s join public.needs n on n.id=s.need_id join public.need_geography g on g.need_id=n.id
        where s.need_id=v_agreement.need_id and s.resolved_location is not null
          and private.resolved_location_record_valid(s.resolved_location,n.task_country_code,g.public_topology,s.exact_address,n.requester_account_id)
      ) then
        raise exception 'LOCATION_NOT_SET' using errcode = 'P0001';
      end if;
    end if;
  end if;

  if p_granted then
    insert into public.access_grants (
      agreement_id,
      channel,
      granted_by_account_id,
      granted_to_account_id,
      status,
      granted_at,
      revoked_at,
      expires_at
    ) values (
      p_agreement_id,
      p_channel,
      v_uid,
      v_to,
      'GRANTED',
      statement_timestamp(),
      null,
      null
    )
    on conflict (agreement_id, channel, granted_by_account_id, granted_to_account_id)
    do update set
      status = 'GRANTED',
      granted_at = statement_timestamp(),
      revoked_at = null,
      expires_at = null
    returning id into v_grant_id;
  else
    update public.access_grants
       set status = 'REVOKED',
           revoked_at = coalesce(revoked_at, statement_timestamp())
     where agreement_id = p_agreement_id
       and channel = p_channel
       and granted_by_account_id = v_uid
       and granted_to_account_id = v_to
    returning id into v_grant_id;
  end if;

  return jsonb_build_object(
    'agreementId', p_agreement_id,
    'channel', p_channel,
    'grantedByAccountId', v_uid,
    'grantedToAccountId', v_to,
    'granted', p_granted,
    'grantId', v_grant_id,
    'authoritative', true
  );
end;
$function$
-- WI17_PREIMAGE_END public.rpc_set_contact_grant(uuid,text,boolean)
