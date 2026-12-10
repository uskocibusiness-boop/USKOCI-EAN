CREATE OR REPLACE FUNCTION private.ai_task_review_policy(country text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b private.publication_policy_bundles; refs jsonb; policy jsonb; market jsonb;
begin
 select to_jsonb(m) into market from private.location_market_configs m where m.country_code=country;
 select * into b from private.publication_policy_bundles where id=private.current_publication_policy_bundle('RS_PUBLICATION_POLICY_MINIMUM',country,statement_timestamp());
 if b.id is not null then
  policy:=private.publication_policy_document(b.id);
  select coalesce(jsonb_agg(to_jsonb(r) order by r.rule_id),'[]'::jsonb) into refs from private.publication_policy_rule_refs r where bundle_id=b.id;
 end if;
 return jsonb_build_object('country',country,'market',market,'bundleId',b.id,'version',b.version,
  'contentSha256',case when b.id is null or policy is null then null else
    encode(extensions.digest(convert_to(jsonb_build_object('bundle',to_jsonb(b),'ruleRefs',refs,'policy',policy)::text,'UTF8'),'sha256'),'hex') end);
end $function$
