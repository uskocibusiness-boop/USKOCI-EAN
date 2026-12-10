CREATE OR REPLACE FUNCTION private.support_operator_revision_v5(a uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r integer;begin
 perform pg_advisory_xact_lock_shared(private.support_operator_key_v5());
 select revision into r from private.support_operator_grants_v5 where singleton and account_id=a and active and purpose='PRIVATE_TEST_OWNER_SUPPORT';
 return r;
end $function$
