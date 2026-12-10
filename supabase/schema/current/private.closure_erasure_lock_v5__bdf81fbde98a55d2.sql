CREATE OR REPLACE FUNCTION private.closure_erasure_lock_v5(a uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if a is null then raise exception 'CLOSURE_INPUT_INVALID' using errcode='22023';end if;
 -- Support acquires this global private-test barrier before any involved owner,
 -- quota, source row or media lock. Never invert operator and closure locks.
 perform pg_advisory_xact_lock(private.support_operator_key_v5());
 perform pg_advisory_xact_lock(private.closure_account_key(a));
 perform pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||a::text,0));
end $function$
