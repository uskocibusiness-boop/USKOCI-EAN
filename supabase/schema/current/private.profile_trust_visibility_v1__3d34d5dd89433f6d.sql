CREATE OR REPLACE FUNCTION private.profile_trust_visibility_v1()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- PROFILE-TRUST (2026-10-07): who may read reliabilityPercent, agreedCount and memberSince of a worker profile. One data row,
  -- private.marketplace_config 'profile_trust_visibility' {"mode": "OWN_ONLY" | "PUBLIC"}. The owner's privacy decision is open,
  -- so anything other than exactly "PUBLIC" (no row, another word, another JSON type) reads as OWN_ONLY: the person themself only.
  select case when (select c.value->>'mode' from private.marketplace_config c where c.key = 'profile_trust_visibility') = 'PUBLIC'
    then 'PUBLIC' else 'OWN_ONLY' end;
$function$
