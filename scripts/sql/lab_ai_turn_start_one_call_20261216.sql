-- LAB 16.12.2026 (owner): one database round trip before Gemini instead of three (claim, budget, dispatch).
-- Each wrapper runs the existing functions in order in one transaction; their checks and errors are unchanged.
begin;
create or replace function public.rpc_ai_start_need_turn_v2_service(p_account_id uuid, p_conversation_id uuid,
  p_client_request_id uuid, p_user_message text, p_max_cost_microusd bigint)
returns jsonb language plpgsql security definer set search_path to 'pg_catalog' as $function$
declare c jsonb; b jsonb; d boolean; attempt uuid;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode = '42501'; end if;
  c := public.rpc_ai_claim_need_turn_v2_service(p_account_id, p_conversation_id, p_client_request_id, p_user_message);
  if jsonb_typeof(c->'claim') is distinct from 'object' then return jsonb_build_object('claimed', c); end if;
  attempt := (c->'claim'->>'attemptId')::uuid;
  b := public.rpc_ai_test_budget_reserve_service(p_account_id, p_client_request_id, 'LLM', p_max_cost_microusd);
  if (b->>'admitted')::boolean is distinct from true or (b->>'replay')::boolean is true then
    perform public.rpc_ai_fail_need_turn_v2_service(p_account_id, p_conversation_id, p_client_request_id, attempt);
    return jsonb_build_object('claimed', c, 'budget', b);
  end if;
  d := public.rpc_ai_dispatch_need_turn_v2_service(p_account_id, p_conversation_id, p_client_request_id, attempt);
  return jsonb_build_object('claimed', c, 'budget', b, 'dispatched', d);
end $function$;
revoke all on function public.rpc_ai_start_need_turn_v2_service(uuid,uuid,uuid,text,bigint) from public, anon, authenticated;
grant execute on function public.rpc_ai_start_need_turn_v2_service(uuid,uuid,uuid,text,bigint) to service_role;

create or replace function public.rpc_start_worker_ai_turn_service(p_account_id uuid, p_conversation_id uuid,
  p_client_request_id uuid, p_text text, p_max_cost_microusd bigint)
returns jsonb language plpgsql security definer set search_path to 'pg_catalog' as $function$
declare c jsonb; b jsonb; d jsonb; attempt uuid;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode = '42501'; end if;
  c := public.rpc_claim_worker_ai_turn_service(p_account_id, p_conversation_id, p_client_request_id, p_text);
  if (c->>'acquired')::boolean is distinct from true then return jsonb_build_object('claimed', c); end if;
  attempt := (c->'turn'->>'attemptId')::uuid;
  b := public.rpc_ai_test_budget_reserve_service(p_account_id, p_client_request_id, 'LLM', p_max_cost_microusd);
  if (b->>'admitted')::boolean is distinct from true or (b->>'replay')::boolean is true then
    perform public.rpc_fail_worker_ai_turn_service(p_account_id, p_conversation_id, p_client_request_id, attempt);
    return jsonb_build_object('claimed', c, 'budget', b);
  end if;
  d := public.rpc_dispatch_worker_ai_turn_service(p_account_id, p_conversation_id, p_client_request_id, attempt);
  return jsonb_build_object('claimed', c, 'budget', b, 'dispatched', d);
end $function$;
revoke all on function public.rpc_start_worker_ai_turn_service(uuid,uuid,uuid,text,bigint) from public, anon, authenticated;
grant execute on function public.rpc_start_worker_ai_turn_service(uuid,uuid,uuid,text,bigint) to service_role;
commit;
