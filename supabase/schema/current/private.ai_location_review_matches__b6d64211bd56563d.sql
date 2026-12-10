CREATE OR REPLACE FUNCTION private.ai_location_review_matches(cid uuid, ctx jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare r jsonb;geo jsonb;s text;
begin
 r:=private.need_location_review_document(cid);geo:=r#>'{value,geography}';s:=ctx->>'slot';
 if r->>'revision' is distinct from ctx->>'reviewRevision' or r->'editable' is distinct from 'true'::jsonb then return false;end if;
 if s like 'waypoints/%' then
  return coalesce(jsonb_typeof(geo->'waypoints')='array' and (split_part(s,'/',2))::integer<jsonb_array_length(geo->'waypoints'),false);
 end if;
 return coalesce(geo ? s and geo->s<>'null'::jsonb,false);
end $function$
