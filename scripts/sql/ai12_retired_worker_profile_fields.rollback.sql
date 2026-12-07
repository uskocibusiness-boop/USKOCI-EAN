-- AI-12.3 rollback — use only after successful candidate deployment and unchanged postimages.
BEGIN;
-- Source specimen; not an approved standalone rollback.
DO $ai12_source_only$ BEGIN RAISE EXCEPTION 'AI12_SOURCE_ONLY_R10_REVIEW_REQUIRED'; END; $ai12_source_only$;
DO $ai12_guard$
BEGIN
  IF md5(pg_get_functiondef('public.rpc_save_worker_capacity(text,jsonb)'::regprocedure)) IS DISTINCT FROM '6d9b532c25c672c715722844bf8fcbd5' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_TEAM_WRITER'; END IF;
  IF (SELECT proacl::text FROM pg_proc WHERE oid='public.rpc_save_worker_capacity(text,jsonb)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'AI12_TEAM_WRITER_ACL'; END IF;
  IF md5(pg_get_functiondef('private.worker_ai_patch(jsonb,jsonb,uuid,uuid,boolean)'::regprocedure)) IS DISTINCT FROM '8535434122e3f35070bdeb7b485c6f7d' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_PATCH'; END IF;
  IF md5(pg_get_functiondef('public.rpc_patch_worker_ai(uuid,integer,jsonb)'::regprocedure)) IS DISTINCT FROM 'a06686ee34ffd31efdf2904f3559c8a8' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_MANUAL_RPC'; END IF;
  IF (SELECT proacl::text FROM pg_proc WHERE oid='public.rpc_patch_worker_ai(uuid,integer,jsonb)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_MANUAL_RPC_ACL'; END IF;
  IF md5(pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure)) IS DISTINCT FROM '679eb08e23bb7f5624f22011d7ea68e8' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_REVIEW'; END IF;
  IF md5(pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'::regprocedure)) IS DISTINCT FROM '2e26115165477919b681c1c7b911ed64' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_CONFIRMED'; END IF;
  IF md5(pg_get_functiondef('public.rpc_save_worker_ai_review(uuid,text,uuid)'::regprocedure)) IS DISTINCT FROM 'a22c89ea51142ec3c09ae0bc22ae3eda' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_SAVE'; END IF;
  IF md5(pg_get_functiondef('public.rpc_save_worker_availability(text,jsonb)'::regprocedure)) IS DISTINCT FROM 'e86abfee414e3ef314a5d68574b76067' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_WRITER'; END IF;
END;
$ai12_guard$;

DO $ai12_rollback$
BEGIN
 IF to_regprocedure('private.normalize_worker_ai_availability(uuid,uuid,jsonb)') IS NOT NULL THEN RAISE EXCEPTION 'AI12_ROLLBACK_NORMALIZER_EXISTS'; END IF;
END;
$ai12_rollback$;
CREATE OR REPLACE FUNCTION private.normalize_worker_ai_availability(pid uuid, aid uuid, p_value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
 SET "DateStyle" TO 'ISO, YMD'
AS $function$ declare 
  p public.app_profiles; before_doc jsonb; after_doc jsonb; wanted jsonb;
  item jsonb; wid uuid; days smallint[]; a time; b time; sd date; ed date;
  ws timestamptz; we timestamptz; rule_ids uuid[]:='{}'; window_ids uuid[]:='{}';
  rules jsonb:='[]'; windows jsonb:='[]'; zone text; previous_token text; p_expected_revision text:=repeat('0',64); begin p.id:=pid; p.account_id:=aid;   if p_expected_revision is null or p_expected_revision !~ '^[0-9a-f]{64}$'
    or jsonb_typeof(p_value) is distinct from 'object' or octet_length(p_value::text)>262144 then
    raise exception 'AVAILABILITY_INPUT_INVALID' using errcode='22023';
  end if;
  if p_value-ARRAY['timezone','availableNow','rules','windows']<>'{}'::jsonb
    or jsonb_typeof(p_value->'availableNow') is distinct from 'boolean'
    or jsonb_typeof(p_value->'timezone') is distinct from 'string'
    or jsonb_typeof(p_value->'rules') is distinct from 'array'
    or jsonb_typeof(p_value->'windows') is distinct from 'array' then
    raise exception 'AVAILABILITY_INPUT_INVALID' using errcode='22023';
  end if;
  zone:=p_value->>'timezone';
  if not private.availability_timezone_valid(zone) then raise exception 'AVAILABILITY_TIMEZONE_INVALID' using errcode='22023'; end if;
  -- Transport/compute safety ceilings, not booking capacity or dispatch policy.
  if jsonb_array_length(p_value->'rules')>128 or jsonb_array_length(p_value->'windows')>512 then
    raise exception 'AVAILABILITY_INPUT_TOO_LARGE' using errcode='22023';
  end if;
  for item in select value from jsonb_array_elements(p_value->'rules') loop
    if jsonb_typeof(item) is distinct from 'object'
      or item-ARRAY['id','weekdays','startTime','endTime','startsOn','endsOn','label','active']<>'{}'::jsonb
      or jsonb_typeof(item->'id') is distinct from 'string'
      or (item->>'id') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
      or jsonb_typeof(item->'weekdays') is distinct from 'array'
      or jsonb_typeof(item->'active') is distinct from 'boolean'
      or jsonb_typeof(item->'label') is distinct from 'string' or length(item->>'label')>256
      or coalesce(item->>'startTime','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9](\.[0-9]{1,6})?)?$'
      or coalesce(item->>'endTime','') !~ '^(([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9](\.[0-9]{1,6})?)?|24:00(:00)?)$'
      or coalesce(item->>'startsOn','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
      or not (item?'endsOn') or (item->'endsOn'<>'null'::jsonb and coalesce(item->>'endsOn','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$') then
      raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023';
    end if;
    if exists(select 1 from jsonb_array_elements(item->'weekdays') d where jsonb_typeof(d)<>'number' or d::text !~ '^[0-6]$') then
      raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023';
    end if;
    select array_agg(d::text::smallint order by d::text::smallint) into days from jsonb_array_elements(item->'weekdays') d;
    if coalesce(cardinality(days),0) not between 1 and 7 or cardinality(days)<>(select count(distinct x) from unnest(days) x) then
      raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023';
    end if;
    begin
      wid:=(item->>'id')::uuid; a:=(item->>'startTime')::time; b:=(item->>'endTime')::time;
      sd:=(item->>'startsOn')::date; ed:=(item->>'endsOn')::date;
    exception when invalid_datetime_format or datetime_field_overflow then raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023'; end;
    if a>=b or not isfinite(sd) or (ed is not null and (not isfinite(ed) or ed<sd)) or wid=any(rule_ids)
      or exists(select 1 from public.profile_availability_rules r where r.id=wid and r.profile_id<>p.id) then
      raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023';
    end if;
    rule_ids:=array_append(rule_ids,wid);
    rules:=rules||jsonb_build_array(jsonb_build_object('id',wid,'weekdays',days,'startTime',a::text,'endTime',b::text,
      'startsOn',sd::text,'endsOn',ed::text,'label',item->>'label','active',(item->>'active')::boolean));
  end loop;
  for item in select value from jsonb_array_elements(p_value->'windows') loop
    if jsonb_typeof(item) is distinct from 'object' or item-ARRAY['id','startsAt','endsAt','state','label']<>'{}'::jsonb
      or jsonb_typeof(item->'id') is distinct from 'string'
      or (item->>'id') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
      or jsonb_typeof(item->'label') is distinct from 'string' or length(item->>'label')>256
      or coalesce(item->>'state','') not in ('AVAILABLE','UNAVAILABLE')
      or coalesce(item->>'startsAt','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](\.[0-9]{1,6})?(Z|[+-](0[0-9]|1[0-5]):[0-5][0-9])$'
      or coalesce(item->>'endsAt','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](\.[0-9]{1,6})?(Z|[+-](0[0-9]|1[0-5]):[0-5][0-9])$' then
      raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023';
    end if;
    begin wid:=(item->>'id')::uuid; ws:=(item->>'startsAt')::timestamptz; we:=(item->>'endsAt')::timestamptz;
    exception when invalid_datetime_format or datetime_field_overflow then raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023'; end;
    if not isfinite(ws) or not isfinite(we) or ws>=we or wid=any(window_ids)
      or exists(select 1 from public.profile_availability_windows w where w.id=wid and w.profile_id<>p.id) then
      raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023';
    end if;
    window_ids:=array_append(window_ids,wid);
    windows:=windows||jsonb_build_array(jsonb_build_object('id',wid,
      'startsAt',to_char(ws,'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'endsAt',to_char(we,'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'state',item->>'state','label',item->>'label'));
  end loop;
  select coalesce(jsonb_agg(x order by x->>'id'),'[]'::jsonb) into rules from jsonb_array_elements(rules) x;
  select coalesce(jsonb_agg(x order by x->>'id'),'[]'::jsonb) into windows from jsonb_array_elements(windows) x;
  wanted:=jsonb_build_object('profileId',p.id,'accountId',p.account_id,'timezone',zone,
    'availableNow',(p_value->>'availableNow')::boolean,'rules',rules,'windows',windows);
 return wanted-array['profileId','accountId']; end $function$;
ALTER FUNCTION private.normalize_worker_ai_availability(uuid,uuid,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.normalize_worker_ai_availability(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.normalize_worker_ai_availability(uuid,uuid,jsonb) TO postgres;
CREATE OR REPLACE FUNCTION public.rpc_patch_worker_ai(p_conversation_id uuid, p_expected_revision integer, p_patch jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; next_candidate jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 next_candidate:=private.worker_ai_patch(s.candidate,p_patch,s.profile_id,s.account_id,true);
 if next_candidate<>s.candidate then update private.worker_ai_sessions set candidate=next_candidate,provider_capacity_draft=private.worker_provider_capacity_draft_next_v1(s.provider_capacity_draft,next_candidate->'skills','{"services":[]}'::jsonb,'[]'::jsonb,null),revision=revision+1 where conversation_id=p_conversation_id; end if;
 return private.worker_ai_document(p_conversation_id);
end $function$;

CREATE OR REPLACE FUNCTION private.worker_ai_patch(base jsonb, patch jsonb, pid uuid, aid uuid, manual boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare result jsonb:=base; k text; v jsonb; loc jsonb; av jsonb; op jsonb; old jsonb; item jsonb;
 rules jsonb; windows jsonb; wanted_days jsonb; remaining jsonb; next_id uuid;
begin
 if patch ?| array['tools','vehicles'] then raise exception 'WORKER_EQUIPMENT_RETIRED' using errcode='22023'; end if;
 if jsonb_typeof(patch) is distinct from 'object' or octet_length(patch::text)>262144
  or patch-array['displayName','bio','skills','tools','vehicles','licenses','teamCapacity','location','availability','workAreas']<>'{}'::jsonb
 then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
 -- Authenticated manual patching cannot attest geocoder output. Only the
 -- service-only completed-turn RPC may submit already-resolved workAreas.
 if manual and patch?'workAreas' then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
 foreach k in array array['displayName','bio'] loop
  if not patch?k then continue; end if; v:=patch->k;
  if jsonb_typeof(v) is distinct from 'string' or length(v#>>'{}')>(case k when 'displayName' then 160 else 4000 end)
   or (case when k='bio' then regexp_replace(v#>>'{}',E'[\n\r\t]','','g') else v#>>'{}' end) ~ '[[:cntrl:]]' then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  result:=jsonb_set(result,array[k],to_jsonb(btrim(v#>>'{}')));
 end loop;
 foreach k in array array['skills','tools','vehicles','licenses'] loop
  if not patch?k then continue; end if; v:=patch->k;
  if jsonb_typeof(v) is distinct from 'array' or jsonb_array_length(v)>50 then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  if exists(select 1 from jsonb_array_elements(v) x where jsonb_typeof(x) is distinct from 'string'
    or length(btrim(x#>>'{}')) not between 1 and 500 or (x#>>'{}') ~ '[[:cntrl:]]')
  then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  result:=jsonb_set(result,array[k],v);
 end loop;
 if patch?'teamCapacity' then
  if jsonb_typeof(patch->'teamCapacity') is distinct from 'number' or (patch->>'teamCapacity') !~ '^([1-9]|[1-4][0-9]|50)$'
  then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  result:=jsonb_set(result,'{teamCapacity}',patch->'teamCapacity');
 end if;
 if patch?'workAreas' then
  v:=private.validate_worker_areas_v1(patch->'workAreas');
  result:=jsonb_set(result,'{workAreas}',v);
 end if;
 if patch?'location' then
  v:=patch->'location';
  if jsonb_typeof(v) is distinct from 'object' or v-array['operatingCountryCode','city','radiusKm','approximatePosition']<>'{}'::jsonb
   or (not manual and v?'approximatePosition') then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  loc:=base->'location'||v;
  if jsonb_typeof(loc->'city') is distinct from 'string' or length(btrim(loc->>'city'))>160
   or (loc->>'city') ~ '[[:cntrl:]]' or jsonb_typeof(loc->'radiusKm') is distinct from 'number'
   or (loc->>'radiusKm') !~ '^([1-9]|[1-9][0-9]|1[0-9][0-9]|200)$' then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  if loc->'operatingCountryCode'<>'null'::jsonb then perform private.require_location_country(loc->'operatingCountryCode'); end if;
  if (v?'city' and v->'city' is distinct from base#>'{location,city}') or
     (v?'operatingCountryCode' and v->'operatingCountryCode' is distinct from base#>'{location,operatingCountryCode}') then
   if not(manual and v?'approximatePosition') then loc:=jsonb_set(loc,'{approximatePosition}','null'); end if;
  end if;
  if loc->'approximatePosition'<>'null'::jsonb then
   item:=loc->'approximatePosition';
   if jsonb_typeof(item) is distinct from 'object' or item-array['latitude','longitude']<>'{}'::jsonb
    or jsonb_typeof(item->'latitude') is distinct from 'number' or jsonb_typeof(item->'longitude') is distinct from 'number'
   then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
   if (item->>'latitude')::numeric not between -90 and 90 or (item->>'longitude')::numeric not between -180 and 180
    or (item->>'latitude')::numeric*500<>round((item->>'latitude')::numeric*500)
    or (item->>'longitude')::numeric*500<>round((item->>'longitude')::numeric*500) then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  end if;
  result:=jsonb_set(result,'{location}',loc);
 end if;
 if patch?'availability' then
  v:=patch->'availability'; av:=base->'availability'; rules:=av->'rules'; windows:=av->'windows';
  if jsonb_typeof(v) is distinct from 'object' or v-array['timezone','availableNow','ruleChanges','windowsUpsert','windowIdsRemove']<>'{}'::jsonb
  then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  foreach k in array array['timezone','availableNow'] loop if v?k then av:=jsonb_set(av,array[k],v->k); end if; end loop;
  foreach k in array array['ruleChanges','windowsUpsert','windowIdsRemove'] loop
   if v?k and (jsonb_typeof(v->k) is distinct from 'array' or jsonb_array_length(v->k)>(case when k='ruleChanges' then 256 else 512 end))
   then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  end loop;
  for op in select value from jsonb_array_elements(coalesce(v->'ruleChanges','[]')) loop
   if jsonb_typeof(op) is distinct from 'object' or op-array['ruleId','weekdays','value']<>'{}'::jsonb
    or not(op?&array['ruleId','weekdays','value']) or jsonb_typeof(op->'weekdays') is distinct from 'array'
    or jsonb_array_length(op->'weekdays') not between 1 and 7
    or exists(select 1 from jsonb_array_elements(op->'weekdays') d where jsonb_typeof(d)<>'number' or d::text !~ '^[0-6]$')
   then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
   wanted_days:=op->'weekdays';
   if jsonb_array_length(wanted_days)<>(select count(distinct d) from jsonb_array_elements(wanted_days) d) then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
   if op->'ruleId'<>'null'::jsonb then
    select x into old from jsonb_array_elements(rules) x where x->'id'=op->'ruleId';
    if not found or not(old->'weekdays' @> wanted_days) then raise exception 'WORKER_AI_RULE_STALE' using errcode='PT409'; end if;
    select coalesce(jsonb_agg(d),'[]') into remaining from jsonb_array_elements(old->'weekdays') d where not(wanted_days @> jsonb_build_array(d));
    select coalesce(jsonb_agg(x),'[]') into rules from jsonb_array_elements(rules) x where x->'id'<>old->'id';
    if jsonb_array_length(remaining)>0 then rules:=rules||jsonb_build_array(jsonb_set(old,'{weekdays}',remaining)); end if;
   end if;
   if op->'value'<>'null'::jsonb then
    item:=op->'value';
    if jsonb_typeof(item) is distinct from 'object' or item-array['startTime','endTime','startsOn','endsOn','label','active']<>'{}'::jsonb
    then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
    next_id:=extensions.gen_random_uuid();
    rules:=rules||jsonb_build_array(item||jsonb_build_object('id',next_id,'weekdays',wanted_days));
   elsif op->'ruleId'='null'::jsonb then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
  end loop;
  for item in select value from jsonb_array_elements(coalesce(v->'windowIdsRemove','[]')) loop
   if not exists(select 1 from jsonb_array_elements(windows) x where x->'id'=item) then raise exception 'WORKER_AI_WINDOW_STALE' using errcode='PT409'; end if;
   select coalesce(jsonb_agg(x),'[]') into windows from jsonb_array_elements(windows) x where x->'id'<>item;
  end loop;
  for op in select value from jsonb_array_elements(coalesce(v->'windowsUpsert','[]')) loop
   if jsonb_typeof(op) is distinct from 'object' or not(op?'id') then raise exception 'WORKER_AI_PATCH_INVALID' using errcode='22023'; end if;
   item:=op;
   if op->'id'='null'::jsonb then item:=jsonb_set(op,'{id}',to_jsonb(extensions.gen_random_uuid()));
   elsif not exists(select 1 from jsonb_array_elements(windows) x where x->'id'=op->'id') then raise exception 'WORKER_AI_WINDOW_STALE' using errcode='PT409';
   else select coalesce(jsonb_agg(x),'[]') into windows from jsonb_array_elements(windows) x where x->'id'<>op->'id'; end if;
   windows:=windows||jsonb_build_array(item);
  end loop;
  av:=av||jsonb_build_object('rules',rules,'windows',windows);
  av:=private.normalize_worker_ai_availability(pid,aid,av);
  result:=jsonb_set(result,'{availability}',av);
 end if;
 return result;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id uuid, p_expected_revision integer, p_activate boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; doc jsonb; missing jsonb:='[]'; expires timestamptz;
 v_source text;v_hints jsonb;v_modes jsonb:='[]'::jsonb;v_item jsonb;v_projection jsonb;
 v_context jsonb;v_retained jsonb:='[]'::jsonb;v_plans jsonb:='[]'::jsonb;v_one jsonb;v_saved_item jsonb;v_plan jsonb;
 v_version bigint;v_fingerprint text;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 perform 1 from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p_activate is null or exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if p_activate then
  if length(s.candidate->>'displayName')<2 then missing:=missing||'"Ime"'::jsonb; end if;
  -- City readiness follows the signed service projection below.
  if jsonb_array_length(s.candidate->'skills')<1 then missing:=missing||'"Veštine"'::jsonb; end if;
 end if;
 if (s.candidate->'location')<> (private.worker_ai_initial(auth.uid())->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 if s.candidate->'tools' is distinct from private.worker_ai_initial(auth.uid())->'tools'
  or s.candidate->'vehicles' is distinct from private.worker_ai_initial(auth.uid())->'vehicles'
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 perform private.normalize_worker_ai_availability(s.profile_id,s.account_id,s.candidate->'availability');
 select * into r from private.worker_ai_reviews where conversation_id=p_conversation_id and revision=s.revision
  and envelope->>'equipmentPolicy'='PRESERVE_LEGACY_NO_WRITE_V1'
  and not (p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2)
  and base_hash=s.base_hash and envelope->'activate'=to_jsonb(p_activate) and expires_at>clock_timestamp()
  and s.revision>0 -- untouched sessions revalidate saved consent on every review
  and envelope->>'classificationState'='READY'
  and envelope->>'classificationCatalogFingerprint'=private.taxonomy_admission_fingerprint_v1()
  order by created_at desc limit 1;
 -- Recompute capacity from current owned declarations, never reuse a legacy
 -- or stale capacity review solely by candidate revision.
 if found then null; end if;
 r.id:=extensions.gen_random_uuid(); expires:=clock_timestamp()+interval '15 minutes';
 doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',r.id,'conversationId',p_conversation_id,'accountId',auth.uid(),
  'profileId',s.profile_id,'revision',s.revision,'profile',s.candidate,'activate',p_activate,'missingRequired',missing,
  'canAccept',jsonb_array_length(missing)=0,'expiresAt',expires);
 -- Use only hints bound to the authenticated worker, this conversation, and
 -- the exact CURRENT candidate/revision/base_hash. They are suggestions only.
 v_source:=encode(extensions.digest(
   convert_to(s.candidate::text||'|'||s.revision::text||'|'||s.base_hash,'UTF8'),'sha256'),'hex');
 select h.proposals into v_hints from private.work_taxonomy_turn_hints_resolved_v1 h
 where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid()
   and h.conversation_id=p_conversation_id and h.source_fingerprint=v_source
   and h.catalog_version=(select catalog_version from private.work_taxonomy_control where singleton=true)
 order by h.created_at desc,h.id desc limit 1;
 if jsonb_typeof(v_hints)='array' then
   for v_item in select value from jsonb_array_elements(v_hints) loop
     if v_item->>'mode' in ('ON_SITE','REMOTE')
       and v_item->>'action' in ('REUSE_EXISTING','REUSE_ALIAS','EXTEND_MODE','CREATE_CHILD','CREATE_NEW_BRANCH') then
       v_modes:=v_modes||jsonb_build_array(jsonb_build_object(
         'service',v_item->>'service','mode',v_item->>'mode'));
     end if;
   end loop;
 end if;

 -- Reuse only independently bound, unchanged services from this owner's
 -- current profile. Any current hint for a service (including invalid/null
 -- modes or actions) takes precedence and prevents silent old-mode fallback.
 perform 1 from private.work_taxonomy_worker_bindings_v1 binding
   where binding.owner_account_id=auth.uid() and binding.profile_id=s.profile_id for share;
 perform 1 from private.worker_execution_mode_choices choice
   where choice.worker_profile_id=s.profile_id for share;
 perform 1 from private.taxonomy_confirmed_worker_modes_v1 mode
   where mode.worker_account_id=auth.uid() for share;
 perform 1 from private.work_taxonomy_worker_capabilities capability
   where capability.worker_account_id=auth.uid() for share;
 v_context:=private.worker_ai_service_mode_context_v1(auth.uid(),p_conversation_id);
 -- An untouched new session may also reuse the current DRAFT Save witness
 -- validated by context. Any user turn/edit or hint excludes this fallback.
 for v_item in select value from jsonb_array_elements((v_context->'savedServices')||
   case when s.revision=0 and s.candidate=private.worker_ai_initial(auth.uid())
     and not exists(select 1 from private.worker_ai_turns t where t.conversation_id=p_conversation_id)
     and not exists(select 1 from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.account_id=auth.uid() and h.conversation_id=p_conversation_id)
   then v_context->'draftServices' else '[]'::jsonb end) loop
   if not exists(select 1 from jsonb_array_elements(coalesce(v_hints,'[]'::jsonb)) h
     where private.taxonomy_normalize_v1(h->>'service')=private.taxonomy_normalize_v1(v_item->>'service'))
   and not exists(
     -- Absence in the newest turn cannot undo a prior explicit change in this
     -- conversation. A stale proposal may prevent fallback, never grant it.
     select 1 from (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and h.source_fingerprint is distinct from v_source
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service'))
       order by h.created_at desc,h.id desc limit 1) previous
     where exists(select 1 from jsonb_array_elements(previous.proposals) p
       where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service')
       and (p->>'action' is distinct from 'REUSE_EXISTING' or not exists(
         select 1 from jsonb_array_elements(v_context->'savedServices') saved
         where saved->>'service'=v_item->>'service' and saved->>'mode'=p->>'mode'
           and saved->>'categoryId'=p->>'categoryId' and saved->'handoff' is not distinct from p->'handoff')))
     or exists(select 1 from jsonb_array_elements(v_context->'savedServices') saved
       where saved->>'service'=v_item->>'service' and not exists(
         select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(v_item->>'service')
           and saved->>'mode'=p->>'mode' and saved->>'categoryId'=p->>'categoryId'
           and saved->'handoff' is not distinct from p->'handoff')))
   then
     v_modes:=v_modes||jsonb_build_array(jsonb_build_object('service',v_item->>'service','mode',v_item->>'mode'));
     v_retained:=v_retained||jsonb_build_array(v_item);
   end if;
 end loop;
 select coalesce(jsonb_agg(m.value ORDER BY skill.ord,m.value->>'mode'),'[]'::jsonb) into v_modes
 from jsonb_array_elements(v_modes) m(value) join jsonb_array_elements(s.candidate->'skills') with ordinality skill(value,ord)
   on skill.value=to_jsonb(m.value->>'service');
 v_projection:=private.taxonomy_review_candidate_projection_v2(
   'WORKER_CAPABILITY',s.candidate->'skills',v_modes,auth.uid(),p_conversation_id);
 if v_projection->>'status' in ('READY','PENDING_CLASSIFICATION') and v_retained<>'[]'::jsonb then
   select catalog_version into v_version from private.work_taxonomy_control where singleton;
   v_fingerprint:=private.taxonomy_admission_fingerprint_v1();
   -- Existing per-service projection validates every new plan. Only a verified
   -- saved semantic ID may fill a missing old synonym, without a new model call.
   for v_item in select value from jsonb_array_elements(v_modes) loop
     v_one:=private.taxonomy_review_candidate_projection_v2('WORKER_CAPABILITY',
       jsonb_build_array(v_item->>'service'),jsonb_build_array(v_item),auth.uid(),p_conversation_id);
     select value into v_saved_item from jsonb_array_elements(v_retained) x(value)
       where value->>'service'=v_item->>'service' and value->>'mode'=v_item->>'mode';
     if v_one->>'status'='READY' then
       v_plan:=v_one#>'{classificationCandidates,0}';
       if v_saved_item is not null and v_plan->>'categoryId' is distinct from v_saved_item->>'categoryId' then
         v_plans:='[]'::jsonb;exit;
       end if;
     elsif v_one->>'status'='PENDING_CLASSIFICATION' and v_saved_item is not null then
       select jsonb_build_object('action','REUSE_EXISTING','service',v_item->>'service','mode',v_item->>'mode',
         'categoryId',c.id,'categoryLabel',c.label,'categoryParentId',c.parent_id,
         'reason','Previously signed and saved service identity','catalogVersion',v_version)
       into v_plan from private.work_taxonomy_categories c where c.id::text=v_saved_item->>'categoryId'
         and c.state='ESTABLISHED' and private.taxonomy_category_path_valid_v1(c.id)
         and private.taxonomy_risk_triage_v1(v_item->>'service')='LOW_RISK_CANDIDATE'
         and private.taxonomy_risk_triage_v1(c.label)='LOW_RISK_CANDIDATE';
       if v_plan is null then v_plans:='[]'::jsonb;exit;end if;
     else v_plans:='[]'::jsonb;exit;end if;
     if v_saved_item ? 'handoff' then v_plan:=v_plan||jsonb_build_object('handoff',v_saved_item->'handoff');end if;
     v_plans:=v_plans||jsonb_build_array(v_plan);
   end loop;
   if jsonb_array_length(v_plans)=jsonb_array_length(v_modes) and pg_column_size(v_plans)<=16000
      and v_version=(select catalog_version from private.work_taxonomy_control where singleton)
      and v_fingerprint=private.taxonomy_admission_fingerprint_v1() then
     v_projection:=v_projection||jsonb_build_object('status','READY','classificationCandidates',v_plans,
       'reviewedServiceModes',v_modes,'visibleServices',v_modes,
       'classificationCatalogVersion',v_version,'classificationCatalogFingerprint',v_fingerprint);
   else v_projection:=private.taxonomy_review_exact_projection_v1('WORKER_CAPABILITY',s.candidate->'skills','[]'::jsonb);end if;
 end if;
 -- A projected mode is not consent to restore a handoff explicitly changed
 -- earlier in this conversation. A later turn may omit that old service;
 -- only a fresh projected handoff can supersede the last explicit change.
 if v_projection->>'status'='READY' then
   if exists(select 1 from jsonb_array_elements(v_projection->'classificationCandidates') plan
     join jsonb_array_elements(v_context->'savedServices') saved
       on saved->>'service'=plan->>'service' and saved->>'mode'=plan->>'mode'
         and saved->>'categoryId'=plan->>'categoryId'
     cross join lateral (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
             and p->>'mode'='REMOTE' and p?'handoff')
       order by h.created_at desc,h.id desc limit 1) previous
     where plan->>'mode'='REMOTE' and not(plan?'handoff')
       and exists(select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
           and p->>'mode'='REMOTE' and p?'handoff'
           and p->'handoff' is distinct from saved->'handoff')) then
     v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   end if;
 end if;
 v_projection:=private.taxonomy_preserve_review_handoff_v1(v_projection,auth.uid(),p_conversation_id);
 doc:=doc||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'reviewedServiceModes',v_projection->'reviewedServiceModes',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint');

 if p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2
    and private.worker_remote_review_ready_v1(doc) IS NOT TRUE
    and (doc->>'classificationState'='READY'
      and jsonb_array_length(private.validate_worker_areas_v1(
        coalesce(s.candidate->'workAreas','[]'::jsonb)))>0) IS NOT TRUE then
   if jsonb_typeof(doc->'reviewedServiceModes')='array'
      and jsonb_array_length(doc->'reviewedServiceModes')>0
      and not exists(select 1 from jsonb_array_elements(doc->'reviewedServiceModes') m
        where m->>'mode' is distinct from 'REMOTE') then
     missing:=missing||'"Potvrda usluga za rad na daljinu"'::jsonb;
   else missing:=missing||'"Mesto rada"'::jsonb; end if;
 end if;
 doc:=doc||jsonb_build_object('missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
 -- Reserved receipt plans never originate from ordinary intake.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_RESERVED_PLAN' USING ERRCODE='42501'; END IF;
 doc:=private.worker_provider_capacity_review_v1(auth.uid(),p_conversation_id,doc);
 -- Sign BEFORE storing or returning the owner-visible review.

 doc:=doc||jsonb_build_object('equipmentPolicy','PRESERVE_LEGACY_NO_WRITE_V1');
 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',s.base_hash))::text,'sha256'),'hex'));
 insert into private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 values(r.id,auth.uid(),p_conversation_id,s.revision,s.base_hash,doc,expires);
 return doc;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_prepare_worker_ai_review_taxonomy_confirmed(p_conversation_id uuid, p_expected_revision integer, p_activate boolean, p_selected_modes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; doc jsonb; missing jsonb:='[]'; expires timestamptz;
 v_modes jsonb;v_projection jsonb;v_ordinary jsonb;v_context jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 select * into s from private.worker_ai_sessions where conversation_id=p_conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 perform 1 from public.ai_conversations where id=p_conversation_id and status='OPEN' for update;
 if not found or s.safety in ('BLOCK','REVIEW') then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 perform 1 from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if s.revision is distinct from p_expected_revision or s.base_hash<>private.worker_ai_source_hash(auth.uid()) then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p_activate is null or exists(select 1 from private.worker_ai_turns where conversation_id=p_conversation_id and state='PROCESSING') then raise exception 'WORKER_AI_TURN_PENDING' using errcode='55000'; end if;
 if p_activate then
  if length(s.candidate->>'displayName')<2 then missing:=missing||'"Ime"'::jsonb; end if;
  -- City readiness follows the signed service projection below.
  if jsonb_array_length(s.candidate->'skills')<1 then missing:=missing||'"Veštine"'::jsonb; end if;
 end if;
 if (s.candidate->'location')<> (private.worker_ai_initial(auth.uid())->'location')
  and (s.candidate#>'{location,operatingCountryCode}'='null'::jsonb or length(s.candidate#>>'{location,city}')<1)
 then missing:=missing||'"Država i mesto rada"'::jsonb; end if;
 if s.candidate->'tools' is distinct from private.worker_ai_initial(auth.uid())->'tools'
  or s.candidate->'vehicles' is distinct from private.worker_ai_initial(auth.uid())->'vehicles'
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 perform private.normalize_worker_ai_availability(s.profile_id,s.account_id,s.candidate->'availability');
 select * into r from private.worker_ai_reviews where conversation_id=p_conversation_id and revision=s.revision
  and envelope->>'equipmentPolicy'='PRESERVE_LEGACY_NO_WRITE_V1'
  and not (p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2)
  and base_hash=s.base_hash and envelope->'activate'=to_jsonb(p_activate) and expires_at>clock_timestamp()
  and envelope->>'classificationState'='READY'
  and envelope->'reviewedServiceModes'=p_selected_modes
  and envelope->>'classificationCatalogFingerprint'=private.taxonomy_admission_fingerprint_v1()
  order by created_at desc limit 1;
 -- Recompute capacity from current owned declarations, never reuse a legacy
 -- or stale capacity review solely by candidate revision.
 if found then null; end if;
 r.id:=extensions.gen_random_uuid(); expires:=clock_timestamp()+interval '15 minutes';
 doc:=jsonb_build_object('schemaVersion','WORKER_PROFILE_V1','reviewId',r.id,'conversationId',p_conversation_id,'accountId',auth.uid(),
  'profileId',s.profile_id,'revision',s.revision,'profile',s.candidate,'activate',p_activate,'missingRequired',missing,
  'canAccept',jsonb_array_length(missing)=0,'expiresAt',expires);
 -- Reject missing or unbounded selections. Never infer a mode from skills,
 -- location, model hints or the global worker execution-mode default.
 IF jsonb_typeof(p_selected_modes) IS DISTINCT FROM 'array'
 OR jsonb_array_length(p_selected_modes) NOT BETWEEN 1 AND 24
 OR pg_column_size(p_selected_modes)>8000
 THEN RAISE EXCEPTION 'WORKER_EXPLICIT_MODES_INVALID' USING errcode='22023'; END IF;
 v_modes:=p_selected_modes;
 -- Exact/alias reuse or a validated new child. The signed review contains the
 -- proposed parent and full path, which the owner sees before saving.
 v_projection:=private.taxonomy_review_candidate_projection_v2(
   'WORKER_CAPABILITY',s.candidate->'skills',v_modes,auth.uid(),p_conversation_id);
 -- Selecting a mode is not consent to restore a handoff explicitly changed
 -- earlier in this conversation. A later turn may omit that old service;
 -- only a fresh projected handoff can supersede the last explicit change.
 if v_projection->>'status'='READY' then
   v_context:=private.worker_ai_service_mode_context_v1(auth.uid(),p_conversation_id);
   if exists(select 1 from jsonb_array_elements(v_projection->'classificationCandidates') plan
     join jsonb_array_elements(v_context->'savedServices') saved
       on saved->>'service'=plan->>'service' and saved->>'mode'=plan->>'mode'
         and saved->>'categoryId'=plan->>'categoryId'
     cross join lateral (select h.proposals from private.work_taxonomy_gemini_turn_hints_v1 h
       where h.purpose='WORKER_CAPABILITY' and h.account_id=auth.uid() and h.conversation_id=p_conversation_id
         and exists(select 1 from jsonb_array_elements(h.proposals) p
           where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
             and p->>'mode'='REMOTE' and p?'handoff')
       order by h.created_at desc,h.id desc limit 1) previous
     where plan->>'mode'='REMOTE' and not(plan?'handoff')
       and exists(select 1 from jsonb_array_elements(previous.proposals) p
         where private.taxonomy_normalize_v1(p->>'service')=private.taxonomy_normalize_v1(plan->>'service')
           and p->>'mode'='REMOTE' and p?'handoff'
           and p->'handoff' is distinct from saved->'handoff')) then
     v_projection:=jsonb_build_object('status','PENDING_CLASSIFICATION','classificationCandidates','[]'::jsonb,
       'reviewedServiceModes','[]'::jsonb,'visibleServices','[]'::jsonb,
       'classificationCatalogVersion',null,'classificationCatalogFingerprint',null);
   end if;
 end if;
 -- Reuse the ordinary owner's fresh signed continuity only for the identical
 -- complete selection. A changed mode, stale source/catalog or unresolved plan
 -- must continue through this explicit selection's original result.
 if v_projection->>'status'='PENDING_CLASSIFICATION' then
   v_ordinary:=public.rpc_prepare_worker_ai_review_taxonomy(p_conversation_id,p_expected_revision,p_activate);
   if v_ordinary->>'classificationState'='READY' and v_ordinary->'canAccept'='true'::jsonb
      and v_ordinary->'reviewedServiceModes'=p_selected_modes then
     return v_ordinary;
   end if;
 end if;
 v_projection:=private.taxonomy_preserve_review_handoff_v1(v_projection,auth.uid(),p_conversation_id);
 doc:=doc||jsonb_build_object('classificationState',v_projection->>'status',
   'classificationCandidates',v_projection->'classificationCandidates',
   'reviewedServiceModes',v_projection->'reviewedServiceModes',
   'classificationCatalogVersion',v_projection->'classificationCatalogVersion',
   'classificationCatalogFingerprint',v_projection->'classificationCatalogFingerprint');

 if p_activate and char_length(btrim(coalesce(s.candidate#>>'{location,city}','')))<2
    and private.worker_remote_review_ready_v1(doc) IS NOT TRUE then
   if jsonb_typeof(doc->'reviewedServiceModes')='array'
      and jsonb_array_length(doc->'reviewedServiceModes')>0
      and not exists(select 1 from jsonb_array_elements(doc->'reviewedServiceModes') m
        where m->>'mode' is distinct from 'REMOTE') then
     missing:=missing||'"Potvrda usluga za rad na daljinu"'::jsonb;
   else missing:=missing||'"Mesto rada"'::jsonb; end if;
 end if;
 doc:=doc||jsonb_build_object('missingRequired',missing,'canAccept',jsonb_array_length(missing)=0);
 -- Reserved receipt plans never originate from ordinary intake.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(doc->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   RAISE EXCEPTION 'APPLICATION_SERVICE_RESERVED_PLAN' USING ERRCODE='42501'; END IF;
 doc:=private.worker_provider_capacity_review_v1(auth.uid(),p_conversation_id,doc);
 -- Sign BEFORE storing or returning the owner-visible review.

 doc:=doc||jsonb_build_object('equipmentPolicy','PRESERVE_LEGACY_NO_WRITE_V1');
 doc:=doc||jsonb_build_object('displayedContentDigest',encode(extensions.digest((doc||jsonb_build_object('baseHash',s.base_hash))::text,'sha256'),'hex'));
 insert into private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at)
 values(r.id,auth.uid(),p_conversation_id,s.revision,s.base_hash,doc,expires);
 return doc;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_save_worker_ai_review(p_review_id uuid, p_displayed_digest text, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s private.worker_ai_sessions; r private.worker_ai_reviews; cmd private.worker_ai_saves; p public.app_profiles; value jsonb; receipt jsonb; v_checked jsonb; v_batch jsonb; v_binding jsonb;
 v_application public.marketplace_responses; v_task public.needs; v_marker text;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(auth.uid());
 if p_client_request_id is null then raise exception 'WORKER_AI_ID_REQUIRED' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended('worker-ai-save:'||auth.uid()::text||p_client_request_id::text,0));
 select * into r from private.worker_ai_reviews where id=p_review_id and account_id=auth.uid();
 if not found or r.envelope->>'displayedContentDigest' is distinct from p_displayed_digest then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 select * into s from private.worker_ai_sessions where conversation_id=r.conversation_id and account_id=auth.uid() for update;
 if not found then raise exception 'WORKER_AI_DENIED' using errcode='42501'; end if;
 select * into cmd from private.worker_ai_saves where account_id=auth.uid() and client_request_id=p_client_request_id;
 if found and cmd.review_id<>r.id then raise exception 'WORKER_AI_REQUEST_CONFLICT' using errcode='PT409'; end if;
 select * into cmd from private.worker_ai_saves where review_id=r.id;
 if found then
  IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
   OR NOT EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1 b WHERE b.owner_account_id=auth.uid() AND b.source_review_id=r.id AND b.request_key=cmd.client_request_id AND b.result->>'status'='BOUND_WORKER_SERVICES')
  THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
  return cmd.receipt;
 end if;
 perform 1 from public.ai_conversations where id=s.conversation_id and account_id=auth.uid() and purpose='PROFILE' and status='OPEN' for update;
 if not found then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if;
 -- Lock Need then Response before Profile for the exact receipt version.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') plan
   WHERE plan->>'reason' LIKE 'APPLICATION_SERVICE:%') THEN
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_task FROM public.needs WHERE id=v_application.need_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   SELECT * INTO v_application FROM public.marketplace_responses
    WHERE id=s.open_request_id AND worker_account_id=auth.uid() AND worker_profile_id=s.profile_id FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
   v_marker:='APPLICATION_SERVICE:'||v_application.id::text||':'||v_application.current_version::text;
   IF v_application.need_id IS DISTINCT FROM v_task.id
     OR v_application.submitted_against_need_revision IS DISTINCT FROM v_task.revision
     OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'classificationCandidates') plan
       WHERE plan->>'reason'=v_marker)
   THEN RAISE EXCEPTION 'APPLICATION_SERVICE_TASK_CHANGED' USING ERRCODE='PT409'; END IF;
 END IF;
 select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
 if r.revision<>s.revision or r.base_hash<>private.worker_ai_source_hash(auth.uid()) or r.expires_at<clock_timestamp()
  or r.envelope->'profile'<>s.candidate or r.envelope->'canAccept'<>'true'::jsonb or s.safety in ('BLOCK','REVIEW')
  or exists(select 1 from private.worker_ai_turns where conversation_id=s.conversation_id and state='PROCESSING')
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is not null and (p.id<>s.profile_id or p.profile_status not in ('DRAFT','ACTIVE')) then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
 value:=r.envelope->'profile';
 -- Unconditional for both activate values. Serialize against declaration writes
 -- and revalidate the signed owner/revision/catalog before any profile mutation.
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:provider-capacity:'||auth.uid()::text,0));
 PERFORM 1 FROM private.work_taxonomy_control WHERE singleton FOR UPDATE;
 IF r.envelope->>'providerCapacityPolicy' IS DISTINCT FROM 'SIGNED_PROVIDER_CAPACITY_V1'
 OR r.envelope->>'classificationState' IS DISTINCT FROM 'READY'
 OR r.envelope->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR r.envelope->'missingRequired' IS DISTINCT FROM '[]'::jsonb
 OR jsonb_typeof(value->'skills') IS DISTINCT FROM 'array'
 OR jsonb_typeof(r.envelope->'reviewedProviderCapacities') IS DISTINCT FROM 'array'
 OR r.envelope->'classificationCatalogVersion' IS DISTINCT FROM
    (SELECT to_jsonb(catalog_version) FROM private.work_taxonomy_control WHERE singleton)
 OR r.envelope->>'classificationCatalogFingerprint' IS DISTINCT FROM private.taxonomy_admission_fingerprint_v1()
 OR r.envelope->>'accountId' IS DISTINCT FROM auth.uid()::text
 OR r.envelope->>'profileId' IS DISTINCT FROM s.profile_id::text
 OR r.envelope->>'reviewId' IS DISTINCT FROM r.id::text
 OR r.envelope->>'conversationId' IS DISTINCT FROM s.conversation_id::text
 OR r.envelope->'revision' IS DISTINCT FROM to_jsonb(s.revision)
 OR p_displayed_digest IS DISTINCT FROM encode(extensions.digest(
    ((r.envelope-'displayedContentDigest')||jsonb_build_object('baseHash',r.base_hash))::text,'sha256'),'hex')
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 IF jsonb_array_length(value->'skills') NOT BETWEEN 1 AND 12
 OR jsonb_array_length(r.envelope->'reviewedProviderCapacities')<>jsonb_array_length(value->'skills')
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') x
    WHERE coalesce(x->>'capacity','') NOT IN ('PRIVATE','BUSINESS'))
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 v_checked:=private.worker_provider_capacity_review_v1(auth.uid(),s.conversation_id,r.envelope-'displayedContentDigest');
 IF v_checked->'canAccept' IS DISTINCT FROM 'true'::jsonb
 OR v_checked->'reviewedProviderCapacities' IS DISTINCT FROM r.envelope->'reviewedProviderCapacities'
 THEN RAISE EXCEPTION 'WORKER_CAPACITY_REVIEW_REQUIRED' USING ERRCODE='PT409'; END IF;
 -- WPP01: legacy keys stay on the wire, but may not request a retired-field change.
 -- Compare the reviewed values exactly with the locked current profile (or bootstrap
 -- defaults). Never silently discard a change the owner just reviewed.
 if value->'tools' is distinct from coalesce(to_jsonb(p.tools),'[]'::jsonb)
  or value->'vehicles' is distinct from coalesce(to_jsonb(p.vehicles),'[]'::jsonb)
  or value->'licenses' is distinct from coalesce(to_jsonb(p.licenses),'[]'::jsonb)
  or value->'teamCapacity' is distinct from to_jsonb(coalesce(p.team_capacity,1))
 then raise exception 'WORKER_AI_STALE' using errcode='PT409'; end if;
 if p.id is null then
  insert into public.app_profiles(id,account_id,kind,display_name,bio,skills)
  values(s.profile_id,auth.uid(),'WORKER',value->>'displayName',value->>'bio',
   array(select jsonb_array_elements_text(value->'skills'))) returning * into p;
 else
  update public.app_profiles set display_name=value->>'displayName',bio=value->>'bio',
   skills=array(select jsonb_array_elements_text(value->'skills')) where id=p.id;
 end if;
 if value->'location'<>private.worker_location_document(p.id)-array['profileId','accountId','revision'] then
  perform public.rpc_save_worker_location(private.worker_location_document(p.id)->>'revision',value->'location',true);
 end if;
 perform public.rpc_save_worker_availability(private.worker_availability_document(p.id)->>'revision',value->'availability');
 -- WPP01: preserve existing deprecated capacity; new profiles use the stored default.
 if (r.envelope->>'activate')::boolean then perform private.complete_worker_profile_v1(p.id,r.id,p_displayed_digest); end if;
 update public.ai_conversations set status='COMPLETED',completed_at=clock_timestamp() where id=s.conversation_id;
 receipt:=jsonb_build_object('reviewId',r.id,'conversationId',s.conversation_id,'accountId',auth.uid(),'profileId',p.id,
  'profileStatus',(select profile_status from public.app_profiles where id=p.id),'saved',true,'authoritative',true);
 insert into private.worker_ai_saves(review_id,account_id,client_request_id,receipt) values(r.id,auth.uid(),p_client_request_id,receipt);
 -- All profile changes, existing catalog admission, canonical binding,
 -- declaration ledger trigger and receipt are ONE transaction. Any failure
 -- rolls back even the preceding profile writes and the outbox receipt.
 v_batch:=public.rpc_taxonomy_commit_reviewed_batch_service(auth.uid(),p_client_request_id,'WORKER_CAPABILITY',r.id,r.envelope->'classificationCandidates');
 IF v_batch->>'status' IS DISTINCT FROM 'COMMITTED' THEN RAISE EXCEPTION 'WORKER_BATCH_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 v_binding:=private.worker_bind_confirmed_review_v1(auth.uid(),p_client_request_id,r.id,p.id);
 IF v_binding->>'status' IS DISTINCT FROM 'BOUND_WORKER_SERVICES'
 OR v_binding->>'workerProfileId' IS DISTINCT FROM p.id::text
 OR v_binding->'serviceModeCount' IS DISTINCT FROM to_jsonb(jsonb_array_length(r.envelope->'reviewedServiceModes'))
 THEN RAISE EXCEPTION 'WORKER_BINDING_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 -- Do not rely solely on a binding receipt or the presence of a trigger.
 -- Every exact reviewed service must now have its confirmed declaration.
 IF EXISTS(
  SELECT 1 FROM jsonb_array_elements(r.envelope->'reviewedProviderCapacities') d
  LEFT JOIN LATERAL (
   SELECT min(i->>'categoryId') AS category_id
   FROM jsonb_array_elements(v_batch->'items') i
   WHERE i->>'service'=d->>'service'
   HAVING count(*) BETWEEN 1 AND 2 AND count(DISTINCT i->>'categoryId')=1
     AND count(i->>'categoryId')=count(*)
  ) b ON true
  WHERE b.category_id IS NULL OR
    private.provider_service_capacity_snapshot_v1(auth.uid(),b.category_id::uuid)->>'capacity'
      IS DISTINCT FROM d->>'capacity'
 ) THEN RAISE EXCEPTION 'WORKER_CAPACITY_BINDING_NOT_COMMITTED' USING ERRCODE='PT409'; END IF;
 -- An existing outbox item can only replay the exact committed binding.
 -- Match requeue occurs after the authoritative mode and capacity writes.
 IF receipt->>'profileStatus'='ACTIVE' THEN PERFORM private.requeue_open_needs_for_worker_v5(auth.uid()); END IF;
 UPDATE private.worker_ai_sessions SET base_hash=private.worker_ai_source_hash(auth.uid())
 WHERE conversation_id=s.conversation_id AND account_id=auth.uid();
 return receipt;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_save_worker_availability(p_expected_revision text, p_value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
 SET "DateStyle" TO 'ISO, YMD'
AS $function$
declare
  p public.app_profiles; before_doc jsonb; after_doc jsonb; wanted jsonb;
  item jsonb; wid uuid; days smallint[]; a time; b time; sd date; ed date;
  ws timestamptz; we timestamptz; rule_ids uuid[]:='{}'; window_ids uuid[]:='{}';
  rules jsonb:='[]'; windows jsonb:='[]'; zone text; previous_token text;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
  if not found then raise exception 'WORKER_PROFILE_REQUIRED' using errcode='55000'; end if;
  if p.profile_status not in ('DRAFT','ACTIVE') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
  if p_expected_revision is null or p_expected_revision !~ '^[0-9a-f]{64}$'
    or jsonb_typeof(p_value) is distinct from 'object' or octet_length(p_value::text)>262144 then
    raise exception 'AVAILABILITY_INPUT_INVALID' using errcode='22023';
  end if;
  if p_value-ARRAY['timezone','availableNow','rules','windows']<>'{}'::jsonb
    or jsonb_typeof(p_value->'availableNow') is distinct from 'boolean'
    or jsonb_typeof(p_value->'timezone') is distinct from 'string'
    or jsonb_typeof(p_value->'rules') is distinct from 'array'
    or jsonb_typeof(p_value->'windows') is distinct from 'array' then
    raise exception 'AVAILABILITY_INPUT_INVALID' using errcode='22023';
  end if;
  zone:=p_value->>'timezone';
  if not private.availability_timezone_valid(zone) then raise exception 'AVAILABILITY_TIMEZONE_INVALID' using errcode='22023'; end if;
  -- Transport/compute safety ceilings, not booking capacity or dispatch policy.
  if jsonb_array_length(p_value->'rules')>128 or jsonb_array_length(p_value->'windows')>512 then
    raise exception 'AVAILABILITY_INPUT_TOO_LARGE' using errcode='22023';
  end if;
  for item in select value from jsonb_array_elements(p_value->'rules') loop
    if jsonb_typeof(item) is distinct from 'object'
      or item-ARRAY['id','weekdays','startTime','endTime','startsOn','endsOn','label','active']<>'{}'::jsonb
      or jsonb_typeof(item->'id') is distinct from 'string'
      or (item->>'id') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
      or jsonb_typeof(item->'weekdays') is distinct from 'array'
      or jsonb_typeof(item->'active') is distinct from 'boolean'
      or jsonb_typeof(item->'label') is distinct from 'string' or length(item->>'label')>256
      or coalesce(item->>'startTime','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9](\.[0-9]{1,6})?)?$'
      or coalesce(item->>'endTime','') !~ '^(([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9](\.[0-9]{1,6})?)?|24:00(:00)?)$'
      or coalesce(item->>'startsOn','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
      or not (item?'endsOn') or (item->'endsOn'<>'null'::jsonb and coalesce(item->>'endsOn','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$') then
      raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023';
    end if;
    if exists(select 1 from jsonb_array_elements(item->'weekdays') d where jsonb_typeof(d)<>'number' or d::text !~ '^[0-6]$') then
      raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023';
    end if;
    select array_agg(d::text::smallint order by d::text::smallint) into days from jsonb_array_elements(item->'weekdays') d;
    if coalesce(cardinality(days),0) not between 1 and 7 or cardinality(days)<>(select count(distinct x) from unnest(days) x) then
      raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023';
    end if;
    begin
      wid:=(item->>'id')::uuid; a:=(item->>'startTime')::time; b:=(item->>'endTime')::time;
      sd:=(item->>'startsOn')::date; ed:=(item->>'endsOn')::date;
    exception when invalid_datetime_format or datetime_field_overflow then raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023'; end;
    if a>=b or not isfinite(sd) or (ed is not null and (not isfinite(ed) or ed<sd)) or wid=any(rule_ids)
      or exists(select 1 from public.profile_availability_rules r where r.id=wid and r.profile_id<>p.id) then
      raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023';
    end if;
    rule_ids:=array_append(rule_ids,wid);
    rules:=rules||jsonb_build_array(jsonb_build_object('id',wid,'weekdays',days,'startTime',a::text,'endTime',b::text,
      'startsOn',sd::text,'endsOn',ed::text,'label',item->>'label','active',(item->>'active')::boolean));
  end loop;
  for item in select value from jsonb_array_elements(p_value->'windows') loop
    if jsonb_typeof(item) is distinct from 'object' or item-ARRAY['id','startsAt','endsAt','state','label']<>'{}'::jsonb
      or jsonb_typeof(item->'id') is distinct from 'string'
      or (item->>'id') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
      or jsonb_typeof(item->'label') is distinct from 'string' or length(item->>'label')>256
      or coalesce(item->>'state','') not in ('AVAILABLE','UNAVAILABLE')
      or coalesce(item->>'startsAt','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](\.[0-9]{1,6})?(Z|[+-](0[0-9]|1[0-5]):[0-5][0-9])$'
      or coalesce(item->>'endsAt','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](\.[0-9]{1,6})?(Z|[+-](0[0-9]|1[0-5]):[0-5][0-9])$' then
      raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023';
    end if;
    begin wid:=(item->>'id')::uuid; ws:=(item->>'startsAt')::timestamptz; we:=(item->>'endsAt')::timestamptz;
    exception when invalid_datetime_format or datetime_field_overflow then raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023'; end;
    if not isfinite(ws) or not isfinite(we) or ws>=we or wid=any(window_ids)
      or exists(select 1 from public.profile_availability_windows w where w.id=wid and w.profile_id<>p.id) then
      raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023';
    end if;
    window_ids:=array_append(window_ids,wid);
    windows:=windows||jsonb_build_array(jsonb_build_object('id',wid,
      'startsAt',to_char(ws,'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'endsAt',to_char(we,'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
      'state',item->>'state','label',item->>'label'));
  end loop;
  select coalesce(jsonb_agg(x order by x->>'id'),'[]'::jsonb) into rules from jsonb_array_elements(rules) x;
  select coalesce(jsonb_agg(x order by x->>'id'),'[]'::jsonb) into windows from jsonb_array_elements(windows) x;
  wanted:=jsonb_build_object('profileId',p.id,'accountId',p.account_id,'timezone',zone,
    'availableNow',(p_value->>'availableNow')::boolean,'rules',rules,'windows',windows);
  before_doc:=private.worker_availability_document(p.id);
  -- A lost response may be safely retried: an already-identical result performs
  -- no writes. A stale different document must never erase newer edits.
  if before_doc-'revision'=wanted then
    return jsonb_build_object('saved',true,'idempotentReplay',true,'availability',before_doc);
  end if;
  if before_doc->>'revision'<>p_expected_revision then raise exception 'AVAILABILITY_VERSION_CONFLICT' using errcode='PT409'; end if;
  previous_token:=current_setting('uskoci.profile_mutation',true);
  perform set_config('uskoci.profile_mutation','AVAILABILITY_REVIEW',true);
  insert into public.worker_match_preferences(worker_profile_id,worker_account_id,timezone)
    values(p.id,p.account_id,zone) on conflict(worker_profile_id) do update set timezone=excluded.timezone;
  update public.app_profiles set available_now=(p_value->>'availableNow')::boolean where id=p.id;
  delete from public.profile_availability_rules where profile_id=p.id and not(id=any(rule_ids));
  delete from public.profile_availability_windows where profile_id=p.id and not(id=any(window_ids));
  for item in select value from jsonb_array_elements(rules) loop
    insert into public.profile_availability_rules(id,profile_id,weekdays,start_time,end_time,starts_on,ends_on,label,active)
      values((item->>'id')::uuid,p.id,ARRAY(select x::text::smallint from jsonb_array_elements(item->'weekdays') x),
        (item->>'startTime')::time,(item->>'endTime')::time,(item->>'startsOn')::date,(item->>'endsOn')::date,item->>'label',(item->>'active')::boolean)
      on conflict(id) do update set weekdays=excluded.weekdays,start_time=excluded.start_time,end_time=excluded.end_time,
        starts_on=excluded.starts_on,ends_on=excluded.ends_on,label=excluded.label,active=excluded.active
      where public.profile_availability_rules.profile_id=p.id;
    if not found then raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023'; end if;
  end loop;
  for item in select value from jsonb_array_elements(windows) loop
    insert into public.profile_availability_windows(id,profile_id,starts_at,ends_at,availability_state,label)
      values((item->>'id')::uuid,p.id,(item->>'startsAt')::timestamptz,(item->>'endsAt')::timestamptz,item->>'state',item->>'label')
      on conflict(id) do update set starts_at=excluded.starts_at,ends_at=excluded.ends_at,availability_state=excluded.availability_state,label=excluded.label
      where public.profile_availability_windows.profile_id=p.id;
    if not found then raise exception 'AVAILABILITY_ITEM_INVALID' using errcode='22023'; end if;
  end loop;
  perform set_config('uskoci.profile_mutation',coalesce(previous_token,''),true);
  perform private.requeue_open_needs_for_worker_v5(p.account_id);
  after_doc:=private.worker_availability_document(p.id);
  return jsonb_build_object('saved',true,'idempotentReplay',false,'availability',after_doc);
end;
$function$;

CREATE OR REPLACE FUNCTION public.rpc_save_worker_capacity(p_expected_revision text, p_team_capacity jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p public.app_profiles; before_doc jsonb; wanted integer; prior_token text;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
  if p_expected_revision is null or p_expected_revision !~ '^[0-9a-f]{64}$'
    or jsonb_typeof(p_team_capacity) is distinct from 'number' then
    raise exception 'WORKER_CAPACITY_INPUT_INVALID' using errcode='22023';
  end if;
  if (p_team_capacity#>>'{}')::numeric <> trunc((p_team_capacity#>>'{}')::numeric)
    or (p_team_capacity#>>'{}')::numeric not between 1 and 50 then
    raise exception 'WORKER_CAPACITY_INPUT_INVALID' using errcode='22023';
  end if;
  wanted:=(p_team_capacity#>>'{}')::integer;
  -- Existing submit/selection also lock this profile. No second allocation model.
  select * into p from public.app_profiles where account_id=auth.uid() and kind='WORKER' for update;
  if not found then raise exception 'WORKER_PROFILE_REQUIRED' using errcode='55000'; end if;
  if p.profile_status not in ('DRAFT','ACTIVE') then raise exception 'WORKER_PROFILE_RESTRICTED' using errcode='42501'; end if;
  before_doc:=private.worker_capacity_document(p.id);
  if p.team_capacity=wanted then
    return jsonb_build_object('saved',true,'idempotentReplay',true,'capacity',before_doc);
  end if;
  if before_doc->>'revision'<>p_expected_revision then
    raise exception 'WORKER_CAPACITY_VERSION_CONFLICT' using errcode='PT409';
  end if;
  prior_token:=current_setting('uskoci.profile_mutation',true);
  perform set_config('uskoci.profile_mutation','CAPACITY_REVIEW',true);
  update public.app_profiles set team_capacity=wanted where id=p.id;
  perform set_config('uskoci.profile_mutation',coalesce(prior_token,''),true);
  perform private.requeue_open_needs_for_worker_v5(p.account_id);
  return jsonb_build_object('saved',true,'idempotentReplay',false,'capacity',private.worker_capacity_document(p.id));
end;
$function$;

DO $ai12_guard$
BEGIN
  IF md5(pg_get_functiondef('public.rpc_save_worker_capacity(text,jsonb)'::regprocedure)) IS DISTINCT FROM '890754e50d39dc80e1f147a6d4037423' THEN RAISE EXCEPTION 'AI12_PREIMAGE_TEAM_WRITER'; END IF;
  IF (SELECT proacl::text FROM pg_proc WHERE oid='public.rpc_save_worker_capacity(text,jsonb)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'AI12_TEAM_WRITER_ACL'; END IF;
  IF md5(pg_get_functiondef('private.worker_ai_patch(jsonb,jsonb,uuid,uuid,boolean)'::regprocedure)) IS DISTINCT FROM 'be02113a7793650154d3879aabf05dc1' THEN RAISE EXCEPTION 'AI12_PREIMAGE_PATCH'; END IF;
  IF md5(pg_get_functiondef('public.rpc_patch_worker_ai(uuid,integer,jsonb)'::regprocedure)) IS DISTINCT FROM '5984312022e3362d53c07dcb67d06c3e' THEN RAISE EXCEPTION 'AI12_PREIMAGE_MANUAL_RPC'; END IF;
  IF (SELECT proacl::text FROM pg_proc WHERE oid='public.rpc_patch_worker_ai(uuid,integer,jsonb)'::regprocedure) IS DISTINCT FROM '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}' THEN RAISE EXCEPTION 'AI12_PREIMAGE_MANUAL_RPC_ACL'; END IF;
  IF md5(pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)'::regprocedure)) IS DISTINCT FROM 'a741f7fd9e69d0b896549d56c1600ddb' THEN RAISE EXCEPTION 'AI12_PREIMAGE_REVIEW'; END IF;
  IF md5(pg_get_functiondef('public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)'::regprocedure)) IS DISTINCT FROM '5f75564a521aa9ee0ed31d0215c4e0dd' THEN RAISE EXCEPTION 'AI12_PREIMAGE_CONFIRMED'; END IF;
  IF md5(pg_get_functiondef('public.rpc_save_worker_ai_review(uuid,text,uuid)'::regprocedure)) IS DISTINCT FROM 'e7a7cbbdd2ecc3c0509d80300718d92b' THEN RAISE EXCEPTION 'AI12_PREIMAGE_SAVE'; END IF;
  IF md5(pg_get_functiondef('public.rpc_save_worker_availability(text,jsonb)'::regprocedure)) IS DISTINCT FROM '1e7f417bb69e334305366ded32cad4ad' THEN RAISE EXCEPTION 'AI12_PREIMAGE_WRITER'; END IF;
  IF md5(pg_get_functiondef('private.normalize_worker_ai_availability(uuid,uuid,jsonb)'::regprocedure)) IS DISTINCT FROM '9b5065e302cf16fd4c53ee0a80d68a64' THEN RAISE EXCEPTION 'AI12_PREIMAGE_NORMALIZER'; END IF;
END;
$ai12_guard$;

COMMIT;
