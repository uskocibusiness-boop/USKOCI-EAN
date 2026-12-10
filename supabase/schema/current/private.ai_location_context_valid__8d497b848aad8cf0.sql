CREATE OR REPLACE FUNCTION private.ai_location_context_valid(v jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare p jsonb;a jsonb;
begin
 if v is null or jsonb_typeof(v)<>'object' or octet_length(v::text)>40000
 or (select count(*) from jsonb_object_keys(v))<>9
 or not(v ?& array['version','promptToken','reviewRevision','slot','phase','question','query','proposal','alternatives'])
 or v->'version'<>'1'::jsonb
 or jsonb_typeof(v->'promptToken')<>'string' or v->>'promptToken'!~*'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
 or jsonb_typeof(v->'reviewRevision')<>'string' or v->>'reviewRevision'!~'^[0-9a-f]{64}$'
 or jsonb_typeof(v->'slot')<>'string' or v->>'slot'!~'^(start|end|serviceArea|waypoints/([0-9]|1[0-9]))$'
 or jsonb_typeof(v->'phase') is distinct from 'string' or coalesce(v->>'phase','') not in('PROPOSAL','AMBIGUOUS','UNRESOLVED')
 or jsonb_typeof(v->'question')<>'string' or char_length(btrim(v->>'question')) not between 1 and 300
 or jsonb_typeof(v->'query')<>'string' or char_length(v->>'query')>1000
 or jsonb_typeof(v->'alternatives')<>'array' or jsonb_array_length(v->'alternatives')>20 then return false;end if;
 p:=v->'proposal';
 if (v->>'phase'='PROPOSAL') is distinct from (p<>'null'::jsonb) then return false;end if;
 if p<>'null'::jsonb and (jsonb_typeof(p)<>'object' or (select count(*) from jsonb_object_keys(p))<>2
 or not(p ?& array['id','label']) or jsonb_typeof(p->'id')<>'string'
 or p->>'id'!~*'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
 or jsonb_typeof(p->'label')<>'string' or char_length(btrim(p->>'label')) not between 1 and 1000) then return false;end if;
 if v->>'phase'='AMBIGUOUS' and jsonb_array_length(v->'alternatives')<2
 or v->>'phase'='UNRESOLVED' and jsonb_array_length(v->'alternatives')<>0 then return false;end if;
 for a in select value from jsonb_array_elements(v->'alternatives') loop
  if jsonb_typeof(a)<>'object' or (select count(*) from jsonb_object_keys(a))<>2 or not(a ?& array['id','label'])
  or jsonb_typeof(a->'id')<>'string' or char_length(btrim(a->>'id')) not between 1 and 160
  or jsonb_typeof(a->'label')<>'string' or char_length(btrim(a->>'label')) not between 1 and 1000 then return false;end if;
 end loop;
 return (select count(*)=count(distinct value->>'id') from jsonb_array_elements(v->'alternatives'));
exception when others then return false;
end $function$
