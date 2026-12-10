-- Dopuna 9 t.17: a refused voice upload keeps the finite parser phase on the attempt (the Edge log line alone is gone after a day;
-- the 6.12. refusals after the WI-35 parser fix could not be diagnosed). Old Edge builds still send {} and keep working.
-- Order: this SQL first, then uskoci-media (it sends {"reason": ...}).
begin;
do $g$ begin if md5(pg_get_functiondef('public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)'::regprocedure)) is distinct from '6f79986f2dc25215e9e9fd02f6952ff7' then raise exception 'VF_PREIMAGE_CHANGED'; end if; end $g$;
alter table private.agreement_voice_uploads_v1 add column failure_reason text;
alter table private.agreement_voice_uploads_v1 add constraint agreement_voice_uploads_v1_failure_reason_check check (failure_reason is null or (state = 'FAILED' and failure_reason in ('VOICE_SIZE_INVALID','VOICE_CONTAINER_INVALID','VOICE_FORMAT_UNSUPPORTED','VOICE_DURATION_INVALID','VOICE_PARSER_EXCEPTION')));
CREATE OR REPLACE FUNCTION public.rpc_agreement_voice_upload_service_v1(p_account_id uuid, p_session_id uuid, p_operation text, p_agreement_id uuid, p_version integer, p_key uuid, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_voice_uploads_v1; ag public.agreements; v jsonb := coalesce(p_input, '{}'); acquired boolean := false; items jsonb;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode = '42501'; end if;
  if p_account_id is null or p_agreement_id is null or jsonb_typeof(v) <> 'object' or p_operation is null
     or p_operation not in ('CLAIM','READ','CANCEL','LIST','STAGE','DISPATCH','SETTLE','FAIL') then
    raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
  end if;
  if p_operation <> 'SETTLE' and not private.push_session_valid(p_account_id, p_session_id) then raise exception 'AUTH_REQUIRED' using errcode = '28000'; end if;
  if p_operation = 'LIST' then
    if v <> '{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
    perform private.agreement_voice_context_v1(p_account_id, p_agreement_id, null, false);
    select coalesce(jsonb_agg(private.agreement_voice_document_v1(x) order by x.created_at desc), '[]') into items
      from (select * from private.agreement_voice_uploads_v1 where account_id = p_account_id and agreement_id = p_agreement_id
              and state not in ('FAILED','CANCELLED') and attached_message_id is null order by created_at desc limit 20) x;
    return jsonb_build_object('accountId', p_account_id, 'agreementId', p_agreement_id, 'uploads', items, 'authoritative', true);
  end if;
  if p_key is null or p_version is null or p_version < 1 then raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
  if p_operation in ('CLAIM','STAGE','DISPATCH') then
    ag := private.agreement_voice_context_v1(p_account_id, p_agreement_id, p_version, true);
  elsif p_operation <> 'SETTLE' then
    perform private.agreement_voice_context_v1(p_account_id, p_agreement_id, null, false);
  end if;
  perform pg_advisory_xact_lock(private.agreement_voice_key_v1(p_account_id));
  select * into a from private.agreement_voice_uploads_v1 where account_id = p_account_id and client_request_id = p_key for update;
  if found and (a.agreement_id <> p_agreement_id or a.agreement_version <> p_version) then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409'; end if;
  if p_operation in ('READ','CANCEL','DISPATCH') and v <> '{}' then raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
  -- Dopuna 9 t.17: FAIL may carry the finite phase the server parser refused (never bytes, names or paths).
  if p_operation = 'FAIL' and v <> '{}' and (v - 'reason' <> '{}' or jsonb_typeof(v->'reason') <> 'string' or v->>'reason' not in ('VOICE_SIZE_INVALID','VOICE_CONTAINER_INVALID','VOICE_FORMAT_UNSUPPORTED','VOICE_DURATION_INVALID','VOICE_PARSER_EXCEPTION')) then
    raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023'; end if;
  if p_operation = 'READ' then
    if a.id is null then
      return jsonb_build_object('receipt', jsonb_build_object('accountId', p_account_id, 'agreementId', p_agreement_id, 'agreementVersion', p_version, 'clientRequestId', p_key,
        'assetId', null, 'state', 'ABSENT', 'attachedMessageId', null, 'voice', null, 'authoritative', true));
    end if;
  elsif p_operation = 'CANCEL' then
    if a.id is null then
      insert into private.agreement_voice_uploads_v1(account_id, agreement_id, agreement_version, client_request_id, state, cancelled_at)
        values (p_account_id, p_agreement_id, p_version, p_key, 'CANCELLED', clock_timestamp()) returning * into a;
    elsif a.attached_message_id is null and a.state <> 'CANCELLED' then
      update private.agreement_voice_uploads_v1 set state = 'CANCELLED', cancelled_at = clock_timestamp() where id = a.id returning * into a;
    end if;
  elsif p_operation = 'CLAIM' then
    if v - array['sha256','byteSize','contentType'] <> '{}' or not (v ?& array['sha256','byteSize','contentType'])
       or jsonb_typeof(v->'sha256') <> 'string' or coalesce(v->>'sha256', '') !~ '^[a-f0-9]{64}$'
       or jsonb_typeof(v->'byteSize') <> 'number' or (v->>'byteSize') !~ '^[1-9][0-9]{0,7}$' or (v->>'byteSize')::integer > 4194304
       or jsonb_typeof(v->'contentType') <> 'string' or v->>'contentType' <> 'audio/mp4' then
      raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
    end if;
    if a.id is not null then
      if a.state <> 'CANCELLED' and (a.input_sha256 <> v->>'sha256' or a.input_bytes <> (v->>'byteSize')::integer or a.input_type <> v->>'contentType') then
        raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409';
      end if;
    else
      if (select count(*) from private.agreement_voice_uploads_v1 where account_id = p_account_id and admitted_at > clock_timestamp() - interval '24 hours') >= 60
         or (select count(*) from private.agreement_voice_uploads_v1 where account_id = p_account_id and admitted_at > clock_timestamp() - interval '1 minute') >= 6 then
        raise exception 'MEDIA_RATE_LIMITED' using errcode = '54000';
      end if;
      insert into private.agreement_voice_uploads_v1(account_id, agreement_id, agreement_version, client_request_id, state, input_sha256, input_bytes, input_type, admitted_at)
        values (p_account_id, p_agreement_id, p_version, p_key, 'PROCESSING', v->>'sha256', (v->>'byteSize')::integer, v->>'contentType', clock_timestamp()) returning * into a;
      acquired := true;
    end if;
  elsif a.id is null then raise exception 'MEDIA_NOT_FOUND' using errcode = '42501';
  elsif p_operation = 'STAGE' then
    -- No transformation is made in V1: the validated bytes ARE the input bytes, so the staged hash and size must equal the claimed ones.
    if v - array['attemptId','sha256','byteSize','durationMs'] <> '{}' or not (v ?& array['attemptId','sha256','byteSize','durationMs'])
       or jsonb_typeof(v->'attemptId') <> 'string' or v->>'attemptId' is distinct from a.attempt_id::text
       or jsonb_typeof(v->'sha256') <> 'string' or coalesce(v->>'sha256', '') !~ '^[a-f0-9]{64}$'
       or exists(select 1 from unnest(array['byteSize','durationMs']) k where jsonb_typeof(v->k) <> 'number' or (v->>k) !~ '^[1-9][0-9]{0,7}$')
       or (v->>'byteSize')::integer > 4194304 or (v->>'durationMs')::integer not between 300 and 300000
       or (a.input_sha256 is not null and (v->>'sha256' is distinct from a.input_sha256 or (v->>'byteSize')::integer is distinct from a.input_bytes)) then
      raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
    end if;
    if a.state = 'PROCESSING' then
      update private.agreement_voice_uploads_v1 set state = 'STAGED', validated_sha256 = v->>'sha256',
        storage_path = p_account_id::text || '/agreement-voice-v1/' || a.id::text || '/' || (v->>'sha256') || '.m4a',
        byte_size = (v->>'byteSize')::integer, duration_ms = (v->>'durationMs')::integer where id = a.id returning * into a;
    elsif a.state <> 'CANCELLED' and (a.validated_sha256 is distinct from v->>'sha256' or a.byte_size is distinct from (v->>'byteSize')::integer
        or a.duration_ms is distinct from (v->>'durationMs')::integer) then
      raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409';
    end if;
  elsif p_operation = 'DISPATCH' then
    if a.state = 'STAGED' and a.dispatch_state = 'NOT_DISPATCHED' then
      update private.agreement_voice_uploads_v1 set dispatch_state = 'DISPATCHING' where id = a.id returning * into a; acquired := true;
    end if;
  elsif p_operation = 'SETTLE' then
    if v - array['sha256','outcome'] <> '{}' or not (v ?& array['sha256','outcome']) or jsonb_typeof(v->'sha256') <> 'string'
       or v->>'sha256' is distinct from a.validated_sha256 or v->>'outcome' not in ('STORED','REJECTED') or jsonb_typeof(v->'outcome') <> 'string'
       or a.dispatch_state = 'NOT_DISPATCHED' then
      raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
    end if;
    if a.dispatch_state = 'SETTLED' and a.dispatch_outcome <> v->>'outcome' then raise exception 'MEDIA_COMMAND_CONFLICT' using errcode = 'PT409'; end if;
    update private.agreement_voice_uploads_v1 set dispatch_state = 'SETTLED', dispatch_outcome = v->>'outcome',
      state = case when state = 'CANCELLED' then state when v->>'outcome' = 'STORED' then 'READY' else 'FAILED' end where id = a.id returning * into a;
  elsif p_operation = 'FAIL' then
    if a.state = 'PROCESSING' then update private.agreement_voice_uploads_v1 set state = 'FAILED', failure_reason = v->>'reason' where id = a.id returning * into a; end if;
  end if;
  return private.agreement_voice_transfer_v1(a) || jsonb_build_object('acquired', acquired);
end $function$
;
do $g$ begin if md5(pg_get_functiondef('public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)'::regprocedure)) is distinct from '2d4f53d21c369b30aaad6b854d9fcc41' then raise exception 'VF_POSTIMAGE_CHANGED'; end if; end $g$;
commit;
