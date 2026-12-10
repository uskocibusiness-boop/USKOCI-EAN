CREATE OR REPLACE FUNCTION private.closure_taxonomy_semantic_keys_v1()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ SELECT ARRAY['action','service','mode','reason','parentId','parentCategoryId','existingCategoryId','childLabel','categoryId','categoryIds','catalogVersion','status','profileId','needId','needRevision','services','items','path','rootLabel','label','canonicalKey','executionScope','sourceCategoryId','targetCategoryId','confirmed','active','verification','confidence','classificationState','proposedPath','sourceCanonicalLabel','targetCanonicalLabel','meaning','canonicalAction','canonicalObject','newRoot','handoff','required','shippingCountries','localExchange','city','countryCode']::text[]; $function$
