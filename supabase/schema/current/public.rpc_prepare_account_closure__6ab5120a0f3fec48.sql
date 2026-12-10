CREATE OR REPLACE FUNCTION public.rpc_prepare_account_closure(p_expected_user_id uuid, p_expected_revision integer, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r private.account_closure_requests; c private.account_closure_commands; h text; facts jsonb; receipt jsonb;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000'; end if;
 if p_client_request_id is null or p_expected_revision is null or p_expected_revision<0 or p_expected_revision>=2147483647 then
  raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023'; end if;
 h:=encode(extensions.digest(jsonb_build_object('account',u,'revision',p_expected_revision,'command','PREPARE')::text,'sha256'),'hex');
 perform pg_advisory_xact_lock(private.closure_account_key(u));
 select * into c from private.account_closure_commands where account_id=u and client_request_id=p_client_request_id;
 if found then
  if c.input_hash<>h then raise exception 'REQUEST_ID_REUSED' using errcode='22023'; end if;
  return c.receipt||jsonb_build_object('idempotentReplay',true);
 end if;
 select * into r from private.account_closure_requests where account_id=u;
 if coalesce(r.revision,0)<>p_expected_revision then raise exception 'CLOSURE_REVISION_CONFLICT' using errcode='PT409'; end if;
 -- Never clear an already restricted/failed-execution stage by preparing again.
 if private.closure_account_restricted(u) then raise exception 'ACCOUNT_CLOSING' using errcode='42501'; end if;
 insert into private.account_closure_requests(account_id,state,revision)
 values(u,'REQUESTED',p_expected_revision+1)
 on conflict(account_id) do update set state='REQUESTED',revision=excluded.revision,updated_at=clock_timestamp()
 returning * into r;
 perform private.audit_marketplace(u,'ACCOUNT_CLOSURE_REQUESTED','ACCOUNT',u,r.revision,'{}');
 facts:=private.account_closure_preparation(u);
 update private.account_closure_requests set state=case when jsonb_array_length(facts->'blockers')>0 then 'BLOCKED' else 'NOT_READY' end,
  preparation=facts,prepared_at=(facts->>'observedAt')::timestamptz,updated_at=clock_timestamp() where account_id=u returning * into r;
 receipt:=private.account_closure_document(r)||jsonb_build_object('clientRequestId',p_client_request_id,'idempotentReplay',false);
 insert into private.account_closure_commands(account_id,client_request_id,input_hash,receipt) values(u,p_client_request_id,h,receipt);
 perform private.audit_marketplace(u,'ACCOUNT_CLOSURE_PREPARED','ACCOUNT',u,r.revision,jsonb_build_object('state',r.state));
 return receipt;
end;
$function$
