CREATE OR REPLACE FUNCTION private.taxonomy_handoff_compatible_v1(need_handoff jsonb, worker_handoff jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 -- Historical missing data stays unknown; it is never rewritten as shipment
 -- consent. Existing unqualified tasks keep their prior compatibility policy.
 IF need_handoff IS NULL THEN RETURN true; END IF;
 IF NOT private.taxonomy_handoff_valid_v1(need_handoff) THEN RETURN false; END IF;
 IF need_handoff->'required'='false'::jsonb THEN
   RETURN worker_handoff IS NULL OR (private.taxonomy_handoff_valid_v1(worker_handoff)
     AND worker_handoff->'required'='false'::jsonb);
 END IF;
 IF worker_handoff IS NULL OR NOT private.taxonomy_handoff_valid_v1(worker_handoff)
    OR worker_handoff->'required'<>'true'::jsonb THEN RETURN false; END IF;
 RETURN EXISTS(SELECT 1 FROM jsonb_array_elements_text(coalesce(need_handoff->'shippingCountries','[]'::jsonb)) n(country)
   JOIN jsonb_array_elements_text(coalesce(worker_handoff->'shippingCountries','[]'::jsonb)) w(country) USING(country))
   OR (need_handoff ? 'localExchange' AND worker_handoff ? 'localExchange'
     AND need_handoff#>>'{localExchange,countryCode}'=worker_handoff#>>'{localExchange,countryCode}'
     AND private.taxonomy_normalize_v1(need_handoff#>>'{localExchange,city}')=
         private.taxonomy_normalize_v1(worker_handoff#>>'{localExchange,city}'));
END $function$
