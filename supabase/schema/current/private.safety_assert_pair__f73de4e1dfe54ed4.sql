CREATE OR REPLACE FUNCTION private.safety_assert_pair(a uuid, b uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if a is null or b is null or a=b then raise exception 'INTERACTION_CONTEXT_INVALID' using errcode='42501'; end if;
 perform pg_advisory_xact_lock_shared(private.safety_pair_key(a,b));
 if private.safety_pair_blocked(a,b) then raise exception 'INTERACTION_BLOCKED' using errcode='42501'; end if;
end;
$function$
