CREATE OR REPLACE FUNCTION public.rpc_write_agreement_current_location(p_expected_user_id uuid, p_agreement_id uuid, p_agreement_version integer, p_client_request_id uuid, p_kind text, p_input_sha256 text, p_point jsonb, p_cancel boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); a public.agreements; e public.agreement_execution; c private.agreement_location_commands;
 h text; lat double precision; lon double precision; accuracy double precision; captured timestamptz;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_expected_user_id is distinct from u then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='42501'; end if;
 if p_agreement_id is null or p_agreement_version is null or p_agreement_version<1 or p_client_request_id is null
 or p_kind is null or p_kind not in('REQUEST','SHARE') or p_input_sha256 is null or p_input_sha256 !~ '^[0-9a-f]{64}$' or p_cancel is null
 then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
 select * into a from public.agreements where id=p_agreement_id and u in(requester_account_id,worker_account_id);
 if not found then raise exception 'AGREEMENT_NOT_AVAILABLE' using errcode='42501'; end if;
 perform private.closure_assert_open(a.requester_account_id,a.worker_account_id);
 perform pg_advisory_xact_lock(hashtextextended('uskoci:location-command:'||u::text||':'||p_client_request_id::text,138));
 select * into c from private.agreement_location_commands where actor_account_id=u and client_request_id=p_client_request_id;
 if found then
  if c.agreement_id<>a.id or c.agreement_version<>p_agreement_version or c.kind<>p_kind or c.input_hash<>p_input_sha256
  then raise exception 'LOCATION_KEY_REUSED' using errcode='22023'; end if;
  if p_cancel or c.state='CANCELLED' then return private.agreement_location_receipt(c); end if;
 end if;
 if p_cancel then
  insert into private.agreement_location_commands(actor_account_id,client_request_id,agreement_id,agreement_version,kind,state,input_hash)
  values(u,p_client_request_id,a.id,p_agreement_version,p_kind,'CANCELLED',p_input_sha256) returning * into c;
  return private.agreement_location_receipt(c);
 end if;
 if p_kind='REQUEST' then
  if p_point is not null then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
 else
  if p_point is null or jsonb_typeof(p_point)<>'object' or (select count(*) from jsonb_object_keys(p_point))<>4
  or not p_point ?& array['latitude','longitude','accuracyMeters','capturedAt']
  or jsonb_typeof(p_point->'latitude')<>'number' or jsonb_typeof(p_point->'longitude')<>'number'
  or jsonb_typeof(p_point->'accuracyMeters')<>'number' or jsonb_typeof(p_point->'capturedAt')<>'string'
  then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
  begin
   lat:=(p_point->>'latitude')::double precision;lon:=(p_point->>'longitude')::double precision;
   accuracy:=(p_point->>'accuracyMeters')::double precision;captured:=(p_point->>'capturedAt')::timestamptz;
  exception when others then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end;
  if not(lat between -90 and 90) or not(lon between -180 and 180) or not(accuracy>=0 and accuracy<'Infinity'::float8) or not isfinite(captured)
  then raise exception 'LOCATION_INPUT_INVALID' using errcode='22023'; end if;
 end if;
 h:=encode(extensions.digest(jsonb_build_object('agreement',a.id,'version',p_agreement_version,'kind',p_kind,'point',p_point)::text,'sha256'),'hex');
 if c.actor_account_id is not null then
  if c.semantic_hash<>h then raise exception 'LOCATION_KEY_REUSED' using errcode='22023'; end if;
  return private.agreement_location_receipt(c);
 end if;
 select * into a from public.agreements where id=a.id for update;
 select * into e from public.agreement_execution where agreement_id=a.id for update;
 perform private.safety_assert_pair(a.requester_account_id,a.worker_account_id);
 if a.current_version<>p_agreement_version then raise exception 'VERSION_CONFLICT' using errcode='PT409'; end if;
 if a.status<>'CONFIRMED' or e.agreement_id is null or e.agreement_version<>a.current_version
 or e.state not in('CONFIRMED','AWAITING_REQUESTER') or e.mode not in('PHYSICAL','PICKUP_DELIVERY')
 then raise exception 'LOCATION_NOT_AVAILABLE' using errcode='42501'; end if;
 if (p_kind='SHARE' and u<>a.worker_account_id) or (p_kind='REQUEST' and u<>a.requester_account_id)
 then raise exception 'LOCATION_NOT_AVAILABLE' using errcode='42501'; end if;
 insert into private.agreement_location_commands(actor_account_id,client_request_id,agreement_id,agreement_version,kind,state,input_hash,semantic_hash)
 values(u,p_client_request_id,a.id,a.current_version,p_kind,'COMMITTED',p_input_sha256,h) returning * into c;
 if p_kind='SHARE' then
  insert into private.agreement_location_points(actor_account_id,client_request_id,latitude,longitude,accuracy_meters,captured_at)
  values(u,p_client_request_id,lat,lon,accuracy,captured);
 end if;
 return private.agreement_location_receipt(c);
end; $function$
