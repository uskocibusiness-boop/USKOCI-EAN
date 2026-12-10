CREATE OR REPLACE FUNCTION private.need_publication_location_readiness(p_need_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs; s public.need_sensitive; geo jsonb; slots text[]:='{}'; missing text[]:='{}'; k text; i integer; valid boolean;
begin
  select * into n from public.needs where id=p_need_id;
  select * into s from public.need_sensitive where need_id=p_need_id;
  select public_topology into geo from public.need_geography where need_id=p_need_id;
  begin geo:=private.normalize_task_geography(geo);
  exception when data_exception then geo:=null; end;
  if geo is null or geo->>'mode' is distinct from n.execution_location_mode then
    return jsonb_build_object('mode',coalesce(n.execution_location_mode,'STATIONARY'),'complete',false,'missingSlots','[]'::jsonb);
  end if;
  if geo->>'mode'='REMOTE' then
    return jsonb_build_object('mode','REMOTE','complete',s.resolved_location is null and s.exact_lat is null and s.exact_lng is null
      and nullif(btrim(s.exact_address),'') is null and nullif(btrim(s.access_notes),'') is null
      and n.approximate_lat is null and n.approximate_lng is null
      and coalesce(n.approximate_city,'')='' and coalesce(n.approximate_area,'')='','missingSlots','[]'::jsonb);
  end if;
  if geo ? 'start' then slots:=array_append(slots,'start'); end if;
  for i in 0..coalesce(jsonb_array_length(geo->'waypoints'),0)-1 loop slots:=array_append(slots,'waypoints/'||i::text); end loop;
  if geo ? 'end' then slots:=array_append(slots,'end'); end if;
  if geo ? 'serviceArea' then slots:=array_append(slots,'serviceArea'); end if;
  valid:=s.resolved_location is not null and private.resolved_location_record_valid(s.resolved_location,n.task_country_code,geo,s.exact_address,n.requester_account_id);
  foreach k in array slots loop
    if not coalesce(valid,false) or not exists(select 1 from jsonb_array_elements(s.resolved_location#>'{value,points}') p where p->>'slot'=k) then
      missing:=array_append(missing,k);
    end if;
  end loop;
  return jsonb_build_object('mode',geo->>'mode','complete',coalesce(valid,false) and cardinality(slots)>0 and cardinality(missing)=0,'missingSlots',to_jsonb(missing));
end;
$function$
