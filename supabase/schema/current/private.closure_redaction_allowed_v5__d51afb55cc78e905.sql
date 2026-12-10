CREATE OR REPLACE FUNCTION private.closure_redaction_allowed_v5(rel oid, op text, before_row jsonb, after_row jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.closure_redaction_certificate_v5;keys text[];
begin
 if auth.role() is distinct from 'service_role' or rel is null or op is null or op not in('UPDATE','DELETE') or before_row is null then return false;end if;
 select * into c from private.closure_redaction_certificate_v5 where backend_pid=pg_backend_pid() and transaction_id=txid_current();
 if not found or c.relation_oid<>rel or c.operation<>op
 or c.old_sha256 is distinct from encode(extensions.digest(convert_to(before_row::text,'UTF8'),'sha256'),'hex')
 or not exists(select 1 from private.closure_executions_v5 e join private.closure_actions_v5 a on a.generation=e.generation and a.account_id=e.account_id
  where e.account_id=c.account_id and e.generation=c.generation and e.state='EXECUTING'
   and e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1'
   and a.id=c.action_id and a.kind='RELATIONAL_REDACT' and a.state='DISPATCHED') then return false;end if;
 if op='DELETE' then return after_row is null and c.patch='{}'::jsonb;end if;
 select coalesce(array_agg(k),'{}') into keys from jsonb_object_keys(c.patch) k;
 -- This one generated column is derived from the two erased coordinates. Its
 -- BEFORE value is not materialized yet; executor verifies final NULL afterward.
 if rel='public.needs'::regclass and c.patch@>'{"approximate_lat":null,"approximate_lng":null}'::jsonb then keys:=keys||array['approx_geog'];end if;
 return after_row is not null and after_row@>c.patch
  and (after_row-keys-array['updated_at']) is not distinct from (before_row-keys-array['updated_at']);
end $function$
