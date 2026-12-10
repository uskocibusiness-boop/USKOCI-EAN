CREATE OR REPLACE FUNCTION public.rpc_claim_ai_task_review_evaluation_service(p_account_id uuid, p_review_id uuid, p_need_id uuid, p_need_revision integer, p_binding jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r private.ai_task_reviews; c private.ai_task_review_commands; ctx jsonb;
begin
 if auth.role() is distinct from 'service_role' then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 perform private.closure_assert_open(p_account_id);
 lock table private.publication_policy_bundles,private.publication_policy_rule_refs,private.location_market_configs in share mode;
 select * into r from private.ai_task_reviews where id=p_review_id and account_id=p_account_id;
 if not found then raise exception 'TASK_REVIEW_NOT_FOUND' using errcode='42501'; end if;
 select * into c from private.ai_task_review_commands where review_id=r.id and account_id=p_account_id for update;
 if not found or c.need_id is distinct from p_need_id or c.need_revision is distinct from p_need_revision
 then raise exception 'TASK_REVIEW_COMMAND_MISMATCH' using errcode='42501'; end if;
 if c.state<>'ACCEPTED' then return jsonb_build_object('acquired',false,'attemptId',null,'command',private.ai_task_review_command_document(r.id)); end if;
 if exists(select 1 from jsonb_array_elements(r.envelope->'publicProjection') identity_fact
  where identity_fact->>'key'='need.verified_identity_required' and identity_fact->'value'='true'::jsonb)
 then raise exception 'IDENTITY_VERIFICATION_UNAVAILABLE' using errcode='22023';end if;
 if r.policy_binding is distinct from private.ai_task_review_policy(r.envelope#>>'{location,taskCountryCode}')
 then raise exception 'TASK_REVIEW_POLICY_STALE' using errcode='PT409'; end if;
 ctx:=private.need_publication_context(c.need_id,c.need_revision,p_account_id);
 if ctx->>'kind'<>'READY' or ctx->'binding' is distinct from p_binding then raise exception 'TASK_REVIEW_STALE' using errcode='PT409'; end if;
 update private.ai_task_review_commands set state='EVALUATING',attempt_id=extensions.gen_random_uuid(),
  lease_expires_at=clock_timestamp()+interval '60 seconds',evaluation_binding=p_binding where review_id=r.id returning * into c;
 return jsonb_build_object('acquired',true,'attemptId',c.attempt_id,'command',private.ai_task_review_command_document(r.id));
end $function$
