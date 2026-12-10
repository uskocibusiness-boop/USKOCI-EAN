CREATE OR REPLACE FUNCTION private.finalize_task_replacement(p_candidate uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r jsonb; n public.needs;
begin
 r:=private.task_replacement_origin(p_candidate);
 if r is null then return;end if;
 select * into n from public.needs where id=p_candidate for update;
 if n.requester_account_id is distinct from auth.uid() or n.status<>'DRAFT' then
  raise exception 'TASK_REVIEW_COMMAND_MISMATCH' using errcode='42501';end if;
 perform private.assert_task_replacement_source((r->>'sourceNeedId')::uuid,(r->>'sourceRevision')::integer,r->>'sourceFingerprint');

 if private.task_replacement_material(p_candidate) = private.task_replacement_material((r->>'sourceNeedId')::uuid) then
  raise exception 'NO_MATERIAL_CHANGE' using errcode='P0001';end if;
 perform private.cancel_replaced_task((r->>'sourceNeedId')::uuid,(r->>'sourceRevision')::integer,'Objava zamenjena novom verzijom');
 -- Applicant consent is never transferred. Existing cancellation delivery/read
 -- routing stays valid and points to the original closed task.
end $function$
