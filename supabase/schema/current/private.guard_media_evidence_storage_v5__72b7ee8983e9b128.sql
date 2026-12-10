CREATE OR REPLACE FUNCTION private.guard_media_evidence_storage_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ declare own uuid;protected boolean;begin
 if old.bucket_id<>'profile-media' then return case when tg_op='DELETE' then old else new end;end if;
 if split_part(old.name,'/',1)~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$' then own:=split_part(old.name,'/',1)::uuid;end if;
 if own is null then return case when tg_op='DELETE' then old else new end;end if;
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(own));
 select exists(select 1 from private.owned_media_assets m join private.media_evidence_refs_v5 r on r.asset_id=m.id and r.account_id=m.account_id where m.account_id=own and m.storage_path=old.name)
 or exists(select 1 from private.agreement_media_snapshots_v5 where account_id=own and state='UNRESOLVED')
 or exists(select 1 from private.media_evidence_gaps_v5 where account_id=own)
 or exists(select 1 from private.retention_holds h where h.account_id=own and h.active and (h.conversation_id is null or exists(select 1 from private.owned_media_assets m where m.account_id=own and m.storage_path=old.name and m.conversation_id=h.conversation_id))) into protected;
 if protected and (tg_op='DELETE' or (to_jsonb(new)-array['last_accessed_at']) is distinct from (to_jsonb(old)-array['last_accessed_at']))
 then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return case when tg_op='DELETE' then old else new end;
end $function$
