CREATE OR REPLACE FUNCTION private.capture_case_media_v5(kind text, sid uuid, ver bigint, aid uuid, nid uuid, owner_id uuid, conversation uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare own uuid;n public.needs;
begin
 if kind='RETENTION_HOLD' then
  select h.account_id into own from private.retention_holds h where h.id=sid and h.account_id=owner_id and h.revision=ver and h.active and h.conversation_id is not distinct from conversation;
 elsif kind='SAFETY_REPORT' then
  if not exists(select 1 from private.safety_reports r where r.id=sid and r.agreement_id is not distinct from aid and r.need_id is not distinct from nid) then raise exception 'MEDIA_EVIDENCE_CONTEXT_INVALID';end if;
  if aid is not null then select a.requester_account_id,a.need_id into own,nid from public.agreements a where a.id=aid;
  elsif nid is not null then select requester_account_id into own from public.needs where id=nid;end if;
 elsif kind='AGREEMENT_PROBLEM' then
  select a.requester_account_id,a.need_id into own,nid from public.agreements a join public.agreement_execution e on e.agreement_id=a.id
  where a.id=aid and sid=aid and e.agreement_version=ver and e.problem_opened_at is not null;
 else raise exception 'MEDIA_EVIDENCE_CONTEXT_INVALID';end if;
 if own is null then return;end if;
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(own));
 if kind='RETENTION_HOLD' then
  insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version)
  select m.id,own,kind,sid,ver from private.owned_media_assets m where m.account_id=own and (conversation is null or m.conversation_id=conversation) on conflict do nothing;
 elsif aid is not null then
  insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version)
  select distinct r.asset_id,own,kind,sid,ver from private.media_evidence_refs_v5 r where r.account_id=own and r.source_kind='AGREEMENT_VERSION' and r.source_id=aid on conflict do nothing;
 else
  select * into n from public.needs where id=nid;
  insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version)
  select m.id,own,kind,sid,ver from private.owned_media_assets m where m.account_id=own and m.scope='TASK' and m.storage_path=any(n.public_photo_paths) on conflict do nothing;
 end if;
end $function$
