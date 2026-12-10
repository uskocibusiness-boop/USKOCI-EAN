CREATE OR REPLACE FUNCTION private.support_case_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if tg_op='DELETE' or (to_jsonb(new)-array['status','revision','sequence','updated_at']) is distinct from (to_jsonb(old)-array['status','revision','sequence','updated_at'])
 then raise exception 'SUPPORT_HISTORY_IMMUTABLE' using errcode='55000';end if;return new;
end $function$
