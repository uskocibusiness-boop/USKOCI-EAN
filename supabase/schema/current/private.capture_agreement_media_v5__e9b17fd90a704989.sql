CREATE OR REPLACE FUNCTION private.capture_agreement_media_v5(aid uuid, ver integer, strict_capture boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a public.agreements;n public.needs;s public.need_selections;previous private.agreement_media_snapshots_v5;
 paths jsonb;assets jsonb:='[]';resolution jsonb;resolved boolean:=true;doc jsonb;
begin
 if exists(select 1 from private.agreement_media_snapshots_v5 where agreement_id=aid and agreement_version=ver) then return;end if;
 select * into a from public.agreements where id=aid;
 select * into n from public.needs where id=a.need_id;
 select * into s from public.need_selections where id=a.selection_id;
 if a.id is null or n.id is null or s.need_id is distinct from n.id or not exists(select 1 from public.agreement_versions where agreement_id=aid and version=ver)
 then raise exception 'MEDIA_EVIDENCE_CONTEXT_INVALID' using errcode='55000';end if;
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.requester_account_id));
 if ver>1 then
  select * into previous from private.agreement_media_snapshots_v5 where agreement_id=aid and agreement_version<ver order by agreement_version desc limit 1;
  resolved:=previous.agreement_id is not null and previous.state='RESOLVED';assets:=coalesce(previous.assets,'[]');
 else
  if n.revision=s.need_revision then paths:=to_jsonb(n.public_photo_paths);
  else
   select previous_material_snapshot->'publicPhotoPaths' into paths from private.need_revision_events where need_id=n.id and from_revision=s.need_revision;
   if paths is null then select new_material_snapshot->'publicPhotoPaths' into paths from private.need_revision_events where need_id=n.id and to_revision=s.need_revision;end if;
  end if;
  resolution:=private.resolve_media_snapshot_v5(a.requester_account_id,paths);resolved:=(resolution->>'resolved')::boolean;assets:=resolution->'assets';
 end if;
 if strict_capture and not resolved then raise exception 'MEDIA_EVIDENCE_SOURCE_NOT_READY' using errcode='55000';end if;
 doc:=jsonb_build_object('agreementId',aid,'version',ver,'needId',n.id,'needRevision',s.need_revision,'state',case when resolved then 'RESOLVED' else 'UNRESOLVED' end,'assets',assets);
 insert into private.agreement_media_snapshots_v5(agreement_id,agreement_version,account_id,need_id,need_revision,state,assets,content_sha256)
 values(aid,ver,a.requester_account_id,n.id,s.need_revision,doc->>'state',assets,encode(extensions.digest(convert_to(doc::text,'UTF8'),'sha256'),'hex'));
 insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version)
 select (x->>'assetId')::uuid,a.requester_account_id,'AGREEMENT_VERSION',aid,ver from jsonb_array_elements(assets) x on conflict do nothing;
end $function$
