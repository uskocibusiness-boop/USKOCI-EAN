CREATE OR REPLACE FUNCTION public.rpc_set_notification_preferences_pair_v1(p_expected_user_id uuid, p_requester_settings jsonb, p_requester_revision bigint, p_worker_settings jsonb, p_worker_revision bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_requester jsonb; v_worker jsonb;
begin
  -- A set that is not written comes as (null, null); one half of a pair is invalid, and so is a call that writes nothing.
  if (p_requester_settings is null) <> (p_requester_revision is null)
  or (p_worker_settings is null) <> (p_worker_revision is null)
  or (p_requester_settings is null and p_worker_settings is null) then
    raise exception 'INVALID_NOTIFICATION_PREFERENCES' using errcode='22023'; end if;
  if p_requester_settings is not null then
    v_requester := public.rpc_set_notification_preferences(p_expected_user_id, 'REQUESTER', p_requester_settings, p_requester_revision);
  end if;
  if p_worker_settings is not null then
    v_worker := public.rpc_set_notification_preferences(p_expected_user_id, 'WORKER', p_worker_settings, p_worker_revision);
  end if;
  return jsonb_build_object('REQUESTER', v_requester, 'WORKER', v_worker);
end
$function$
