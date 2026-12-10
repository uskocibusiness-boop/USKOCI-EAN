CREATE OR REPLACE FUNCTION private.support_capture_media_v5(cid uuid, ver integer, snapshot jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare x jsonb;m private.owned_media_assets;p private.agreement_photo_uploads_v5;begin
 for x in select value from jsonb_array_elements(coalesce(snapshot#>'{content,media}','[]')) loop
  if snapshot->>'kind'='AGREEMENT_MESSAGE' then
   select * into p from private.agreement_photo_uploads_v5 where id=(x->>'assetId')::uuid and attached_message_id=(snapshot->>'id')::uuid and agreement_version=(snapshot->>'revision')::integer;
   if not found then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   perform pg_advisory_xact_lock(private.media_evidence_key_v5(p.account_id));
   if p.state<>'READY' or p.sanitized_sha256 is distinct from x->>'sha256' or not exists(select 1 from storage.objects where bucket_id='profile-media' and name=p.storage_path) then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(p.id,p.account_id,'SUPPORT_CASE',cid,ver) on conflict do nothing;
   continue;
  end if;
  select * into m from private.owned_media_assets where id=(x->>'assetId')::uuid;
  if m.id is null then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(m.account_id));
  select * into m from private.owned_media_assets where id=m.id and state='READY' and sanitized_sha256=x->>'sha256';
  if not found or not exists(select 1 from storage.objects where bucket_id='profile-media' and name=m.storage_path) then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
  insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(m.id,m.account_id,'SUPPORT_CASE',cid,ver) on conflict do nothing;
 end loop;
end $function$
