CREATE OR REPLACE FUNCTION private.publication_policy_document(p_bundle_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b private.publication_policy_bundles; r record; head jsonb; item jsonb; rules jsonb:='[]';
  result jsonb; n integer:=0; v text; seen text[]; has_outcome boolean:=false;
begin
  select * into b from private.publication_policy_bundles where id=p_bundle_id;
  if not found then return null; end if;
  head:=b.review_provenance->'evaluatorPolicy';
  if jsonb_typeof(head) is distinct from 'object' or head-ARRAY['schemaVersion','instructions']<>'{}'::jsonb
    or not(head ?& ARRAY['schemaVersion','instructions']) or head->>'schemaVersion'<>'USKOCI_PUBLICATION_POLICY_V1'
    or jsonb_typeof(head->'instructions') is distinct from 'string'
    or char_length(head->>'instructions') not between 1 and 8000 or btrim(head->>'instructions')=''
    or translate(head->>'instructions',chr(9)||chr(10)||chr(13),'') ~ '[[:cntrl:]]'
    or octet_length(b.review_provenance::text)>65536 then return null; end if;
  for r in select rule_id,rule_provenance from private.publication_policy_rule_refs where bundle_id=p_bundle_id order by rule_id loop
    n:=n+1;item:=r.rule_provenance->'evaluation';
    if n>64 or r.rule_id !~ '^[A-Z][A-Z0-9_-]{0,63}$'
      or jsonb_typeof(item) is distinct from 'object' or item-ARRAY['instructions','outcomes','safeReasonCodes']<>'{}'::jsonb
      or not(item ?& ARRAY['instructions','outcomes','safeReasonCodes'])
      or jsonb_typeof(item->'instructions') is distinct from 'string'
      or char_length(item->>'instructions') not between 1 and 4000 or btrim(item->>'instructions')=''
      or translate(item->>'instructions',chr(9)||chr(10)||chr(13),'') ~ '[[:cntrl:]]'
      or jsonb_typeof(item->'outcomes') is distinct from 'array'
      or jsonb_typeof(item->'safeReasonCodes') is distinct from 'array'
      or octet_length(r.rule_provenance::text)>65536 then return null; end if;
    if jsonb_array_length(item->'outcomes')>4 or jsonb_array_length(item->'safeReasonCodes')>64 then return null; end if;
    has_outcome:=has_outcome or jsonb_array_length(item->'outcomes')>0;
    seen:='{}';
    for result in select value from jsonb_array_elements(item->'outcomes') loop
      v:=result#>>'{}';
      if jsonb_typeof(result)<>'string' or v not in ('ALLOW','CLARIFY','REVIEW','BLOCK') or v=any(seen) then return null; end if;
      seen:=array_append(seen,v);
    end loop;
    seen:='{}';
    for result in select value from jsonb_array_elements(item->'safeReasonCodes') loop
      v:=result#>>'{}';
      if jsonb_typeof(result)<>'string' or v !~ '^[A-Z][A-Z0-9_-]{0,63}$' or v=any(seen) then return null; end if;
      seen:=array_append(seen,v);
    end loop;
    rules:=rules||jsonb_build_array(jsonb_build_object('ruleId',r.rule_id,'instructions',item->>'instructions',
      'outcomes',item->'outcomes','safeReasonCodes',item->'safeReasonCodes'));
  end loop;
  if n<1 or not has_outcome then return null; end if;
  result:=head||jsonb_build_object('rules',rules);
  if octet_length(result::text)>65536 then return null; end if;
  -- Executable content is explicitly bound by its review record. Changing text
  -- while retaining old reviewed flags never implicitly reviews new rules.
  if coalesce(b.review_provenance->>'evaluatorContentSha256','') !~ '^[0-9a-f]{64}$'
    or b.review_provenance->>'evaluatorContentSha256' is distinct from encode(extensions.digest(convert_to(result::text,'UTF8'),'sha256'),'hex') then return null; end if;
  return result;
end;
$function$
