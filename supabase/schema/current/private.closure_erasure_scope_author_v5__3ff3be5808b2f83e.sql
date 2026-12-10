CREATE OR REPLACE FUNCTION private.closure_erasure_scope_author_v5(g uuid, v integer)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare cur public.agreement_versions;prior public.agreement_versions;owner_id uuid;seen integer:=0;begin
 -- An unchanged merged scope_note inherits its field author. A price-only
 -- proposal does not transfer authorship of the other participant's scope.
 loop
  select ss.scope_author into owner_id from private.closure_scope_sources_v5 ss join private.closure_executions_v5 ce on ce.generation=ss.generation
   where ss.agreement_id=g and ss.source_kind='VERSION' and ss.source_id=v::text and ss.scope_author is not null order by ce.requested_at,ss.generation limit 1;
  if found then return owner_id;end if;
  select * into cur from public.agreement_versions where agreement_id=g and version=v;
  if not found or jsonb_typeof(cur.terms->'scope_note') is distinct from 'string' then return null;end if;
  if cur.terms->>'scope_note'='' then return null;end if;
  if v=1 then select worker_account_id into owner_id from public.agreements where id=g;return owner_id;end if;
  if cur.supersedes_version is null or cur.supersedes_version>=v then return null;end if;
  select * into prior from public.agreement_versions where agreement_id=g and version=cur.supersedes_version;
  if not found then return null;end if;
  if cur.terms->'scope_note' is distinct from prior.terms->'scope_note' then
   select case when count(*)=1 then (array_agg(p.proposed_by_account_id))[1] else null end into owner_id
   from public.agreement_change_proposals p where p.agreement_id=g and p.base_version=cur.supersedes_version and p.content_hash=cur.content_hash and p.status='ACCEPTED';
   return owner_id;
  end if;
  v:=cur.supersedes_version;seen:=seen+1;if seen>10000 then return null;end if;
 end loop;
end $function$
