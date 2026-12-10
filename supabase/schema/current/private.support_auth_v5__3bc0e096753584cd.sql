CREATE OR REPLACE FUNCTION private.support_auth_v5(expected uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();sid uuid;begin
 if auth.role() is distinct from 'authenticated' or u is null or u is distinct from expected then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 begin sid:=(auth.jwt()->>'session_id')::uuid;exception when invalid_text_representation then raise exception 'AUTH_REQUIRED' using errcode='28000';end;
 if not private.push_session_valid(u,sid) then raise exception 'AUTH_REQUIRED' using errcode='28000';end if;return u;
end $function$
