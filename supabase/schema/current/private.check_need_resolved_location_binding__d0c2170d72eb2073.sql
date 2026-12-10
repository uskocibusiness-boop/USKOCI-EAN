CREATE OR REPLACE FUNCTION private.check_need_resolved_location_binding()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare nid uuid; n public.needs; s public.need_sensitive; geo jsonb; point jsonb; anchor jsonb;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

  if tg_table_name='needs' then nid:=new.id; else nid:=new.need_id; end if;
  select * into n from public.needs where id=nid;
  if not found then return null; end if;
  select * into s from public.need_sensitive where need_id=nid;
  if not found or s.resolved_location is null then return null; end if;
  select public_topology into geo from public.need_geography where need_id=nid;
  if private.resolved_location_record_valid(s.resolved_location,n.task_country_code,geo,s.exact_address,n.requester_account_id) is distinct from true then
    raise exception 'LOCATION_BINDING_CHANGED' using errcode='22023'; end if;
  select p into point from jsonb_array_elements(s.resolved_location#>'{value,points}') p where p->>'slot'='start';
  if s.exact_lat is distinct from (point->>'latitudeE6')::numeric/1000000 or s.exact_lng is distinct from (point->>'longitudeE6')::numeric/1000000 then
    raise exception 'LOCATION_BINDING_CHANGED' using errcode='22023'; end if;
  select p into anchor from jsonb_array_elements(s.resolved_location#>'{value,points}') p
    where p->>'slot'=case when geo->>'mode'='AREA_BASED' and geo ? 'serviceArea' then 'serviceArea' else 'start' end;
  -- GEO-200M: public point on the 0.002-degree grid; points materialized before 2026-11-21 keep the coarser 0.01-degree point.
  if not ((n.approximate_lat is not distinct from round(round((anchor->>'latitudeE6')::numeric/2000)/500,3)
      and n.approximate_lng is not distinct from round(round((anchor->>'longitudeE6')::numeric/2000)/500,3))
    or (n.approximate_lat is not distinct from round((anchor->>'latitudeE6')::numeric/1000000,2)
      and n.approximate_lng is not distinct from round((anchor->>'longitudeE6')::numeric/1000000,2))) then
    raise exception 'LOCATION_BINDING_CHANGED' using errcode='22023'; end if;
  return null;
end;
$function$
