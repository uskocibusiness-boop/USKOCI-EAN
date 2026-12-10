CREATE OR REPLACE FUNCTION private.closure_binding_v5()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p private.retention_policy_sets;m jsonb;d jsonb;rules jsonb;privacy private.legal_document_versions;terms private.legal_document_versions; classes text[];seen text[]:='{}';binding jsonb;
begin
 select * into p from private.retention_policy_sets where retired_at is null and effective_at<=statement_timestamp();
 if not found or p.account_closure_execution is null then return null;end if;m:=p.account_closure_execution;
 if m-ARRAY['schemaVersion','adapterVersion','sourceSha256','privacyDocumentId','privacyContentSha256','authAction','mediaAction','datasets','contentSha256']<>'{}'
 or not(m?&ARRAY['schemaVersion','adapterVersion','sourceSha256','privacyDocumentId','privacyContentSha256','authAction','mediaAction','datasets','contentSha256'])
 or m->'schemaVersion' is distinct from '1'::jsonb or m->>'adapterVersion' is distinct from 'V5_RETAINED_SUBJECT_CLOSURE_V1'
 or m->>'authAction' is distinct from 'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED' or m->>'mediaAction' is distinct from 'DELETE_OWNED_OBJECTS'
 or m->>'sourceSha256' is distinct from (select sha256 from private.closure_source_v5 where singleton)
 or m->>'sourceSha256' is distinct from private.closure_source_digest_v5()
 or jsonb_typeof(m->'datasets') is distinct from 'array'
 or coalesce(m->>'privacyDocumentId','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 or coalesce(m->>'privacyContentSha256','')!~'^[a-f0-9]{64}$'
 or m->>'contentSha256' is distinct from encode(extensions.digest(convert_to((m-'contentSha256')::text,'UTF8'),'sha256'),'hex') then return null;end if;
 select array_agg(code order by code) into classes from private.retention_data_classes where active and required;
 if classes is distinct from (select array_agg(data_class order by data_class) from private.closure_dataset_catalog_v5) then return null;end if;
 if exists(select 1 from private.closure_dataset_catalog_v5 c,unnest(c.relations) r where to_regclass(r) is null) then return null;end if;
 for d in select value from jsonb_array_elements(m->'datasets') loop
  if jsonb_typeof(d) is distinct from 'object' or d-ARRAY['dataClass','action','retentionSeconds','trigger','ruleSha256']<>'{}'
  or not(d?&ARRAY['dataClass','action','retentionSeconds','trigger','ruleSha256']) or not(coalesce(d->>'dataClass','')=any(classes))
  or (d->>'dataClass')=any(seen) or d->>'action' is distinct from 'RETAIN_RESTRICTED' or d->>'trigger' is distinct from 'CLOSURE_REQUESTED'
  or jsonb_typeof(d->'retentionSeconds') is distinct from 'number' or coalesce(d->>'retentionSeconds','')!~'^[1-9][0-9]{0,9}$'
  then return null;end if;
  if (d->>'retentionSeconds')::numeric>2147483647 then return null;end if;
  if d->>'ruleSha256' is distinct from (select encode(extensions.digest(convert_to(to_jsonb(r)::text,'UTF8'),'sha256'),'hex') from private.retention_policy_rules r where policy_id=p.id and data_class=d->>'dataClass') then return null;end if;
  seen:=array_append(seen,d->>'dataClass');
 end loop;
 if cardinality(seen)<>cardinality(classes) then return null;end if;
 select * into privacy from private.legal_document_versions where id=(m->>'privacyDocumentId')::uuid and document_kind='PRIVACY' and is_active
 and published_at<=statement_timestamp() and effective_at<=statement_timestamp() and content_sha256=m->>'privacyContentSha256';
 if not found then return null;end if;
 select * into terms from private.legal_document_versions where document_kind='TERMS' and is_active and published_at<=statement_timestamp() and effective_at<=statement_timestamp();
 if not found then return null;end if;
 select jsonb_agg(to_jsonb(r) order by data_class) into rules from private.retention_policy_rules r where policy_id=p.id;
 binding:=jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'counselReference',p.counsel_reference,'execution',m,'rules',rules,
 'privacy',jsonb_build_object('id',privacy.id,'sha256',privacy.content_sha256),'terms',jsonb_build_object('id',terms.id,'sha256',terms.content_sha256));
 return binding||jsonb_build_object('sha256',encode(extensions.digest(convert_to(binding::text,'UTF8'),'sha256'),'hex'));
end $function$
