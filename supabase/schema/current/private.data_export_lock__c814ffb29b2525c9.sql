CREATE OR REPLACE FUNCTION private.data_export_lock(p_receipt_id uuid, p_account_id uuid DEFAULT NULL::uuid, p_skip_locked boolean DEFAULT false)
 RETURNS data_export_requests
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r public.data_export_requests; u uuid;
begin
 if p_receipt_id is null then raise exception 'INVALID_RECEIPT_ID' using errcode='22023'; end if;
 lock table private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions in share mode;
 select account_id into u from public.data_export_requests where id=p_receipt_id and (p_account_id is null or account_id=p_account_id);
 if not found then
   if p_skip_locked then return null; end if;
   raise exception 'DATA_EXPORT_REQUEST_NOT_FOUND' using errcode='P0002';
 end if;
 -- WI-12 / F-358: one lock order for export and account closure. The closure fence (shared) comes before the export
 -- lock and the request row, as in every closure-fenced writer; closure takes it exclusively before touching these rows.
 -- Before this, a claim held the row and then met the fence in the closure trigger, the reverse of closure redaction.
 if p_skip_locked then
   if not pg_try_advisory_xact_lock_shared(private.closure_account_key(u)) then return null; end if;
   if not pg_try_advisory_xact_lock(hashtextextended('uskoci:data-export:'||u::text,0)) then return null; end if;
   select * into r from public.data_export_requests where id=p_receipt_id and account_id=u for update skip locked;
   if not found then return null; end if;
 else
   perform pg_advisory_xact_lock_shared(private.closure_account_key(u));
   perform pg_advisory_xact_lock(hashtextextended('uskoci:data-export:'||u::text,0));
   select * into r from public.data_export_requests where id=p_receipt_id and account_id=u for update;
 end if;
 if not found or not exists(select 1 from public.app_accounts where id=u) then raise exception 'DATA_EXPORT_REQUEST_NOT_FOUND' using errcode='P0002'; end if;
 return r;
end $function$
