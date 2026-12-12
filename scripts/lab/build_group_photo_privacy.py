"""Build the MB-07 source-only privacy delta from pinned SQL definitions.

The AI-04 privacy candidate is the predecessor of this package.  No database
connection or deployment occurs here.  The generated SQL keeps complete
function definitions so a future integrated installer can review exact bodies.
"""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
AI04 = (ROOT / "scripts/sql/ai04_pin_privacy_20261211.candidate.sql").read_text(encoding="utf-8")
SCHEMA = ROOT / "supabase/schema/current"
OUT = ROOT / "scripts/sql/group_photo_privacy_20261212.candidate.sql"
ROLLBACK = ROOT / "scripts/sql/group_photo_privacy_20261212.rollback.sql"


def function(source: str, name: str) -> str:
    # Each source definition ends at its first matching SQL body delimiter.
    start = re.search(rf"(?im)^CREATE OR REPLACE FUNCTION {re.escape(name)}\(", source)
    if not start:
        raise ValueError(f"Missing {name}")
    end = source.find("$function$;", start.start())
    if end < 0:
        raise ValueError(f"Unterminated {name}")
    return source[start.start():end + len("$function$;")]


def current(name: str) -> str:
    matches = list(SCHEMA.glob(name.replace(".", ".") + "__*.sql"))
    if len(matches) != 1:
        raise ValueError(f"Expected one snapshot for {name}: {matches}")
    return matches[0].read_text(encoding="utf-8").strip()


def replace_once(value: str, old: str, new: str) -> str:
    if value.count(old) != 1:
        raise ValueError(f"Expected exactly one occurrence of {old[:70]!r}; got {value.count(old)}")
    return value.replace(old, new)


names = [
    "private.closure_redaction_relations_v5",
    "private.closure_redaction_scope_v5",
    "private.closure_redaction_patch_v5",
    "private.data_export_dataset_catalog",
    "private.data_export_snapshot",
]
before = {name: function(AI04, name) for name in names}
after = dict(before)

after[names[0]] = replace_once(after[names[0]],
    "'private.group_messages_v5','public.agreement_versions'",
    "'private.group_messages_v5','private.group_photo_uploads_v5','public.agreement_versions'")
after[names[1]] = replace_once(after[names[1]],
    "'private.agreement_photo_uploads_v5','private.agreement_voice_uploads_v1',",
    "'private.agreement_photo_uploads_v5','private.group_photo_uploads_v5','private.agreement_voice_uploads_v1',")
after[names[2]] = replace_once(after[names[2]],
    "if r in('private.owned_media_assets','private.agreement_photo_uploads_v5') then",
    "if r in('private.owned_media_assets','private.agreement_photo_uploads_v5','private.group_photo_uploads_v5') then")
after[names[2]] = replace_once(after[names[2]],
    "elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.');",
    "elsif r='private.group_messages_v5' then p:=jsonb_build_object('body','Sadržaj uklonjen pri zatvaranju naloga.','photo_asset_id',null);")
after[names[3]] = replace_once(after[names[3]],
    '{"key": "ownGroupMessages", "fields": ["id", "groupId", "body", "createdAt"]',
    '{"key": "ownGroupPhotos", "fields": ["id", "groupId", "messageId", "state", "width", "height", "byteSize", "createdAt", "cancelledAt", "bytesIncluded"], "dataClass": "MEDIA_OBJECTS", "ownershipFilter": "t.account_id=REQUEST_ACCOUNT"}, {"key": "ownGroupMessages", "fields": ["id", "groupId", "body", "photoAssetId", "createdAt"]')
after[names[4]] = replace_once(after[names[4]],
    "select 'ownGroupMessages' as key,jsonb_build_object('id',t.id,'groupId',t.group_id,'body',t.body,'createdAt',t.created_at) as value",
    "select 'ownGroupMessages' as key,jsonb_build_object('id',t.id,'groupId',t.group_id,'body',t.body,'photoAssetId',t.photo_asset_id,'createdAt',t.created_at) as value")
after[names[4]] = replace_once(after[names[4]],
    "select 'ownAgreementPhotos',jsonb_build_object('id',t.id,",
    "select 'ownGroupPhotos',jsonb_build_object('id',t.id,'groupId',t.group_id,'messageId',t.attached_message_id,'state',t.state,\n 'width',t.width,'height',t.height,'byteSize',t.byte_size,'createdAt',t.admitted_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.group_photo_uploads_v5 t where t.account_id=p_account_id\n union all select 'ownAgreementPhotos',jsonb_build_object('id',t.id,")

more = ["private.closure_blockers_v5", "public.rpc_start_account_closure_execution"]
for name in more:
    before[name] = current(name)
    after[name] = before[name]
after[more[0]] = replace_once(after[more[0]],
    "or exists(select 1 from private.agreement_voice_uploads_v1 where account_id=a and dispatch_state='DISPATCHING')",
    "or exists(select 1 from private.agreement_voice_uploads_v1 where account_id=a and dispatch_state='DISPATCHING')\n or exists(select 1 from private.group_photo_uploads_v5 where account_id=a and dispatch_state='DISPATCHING')")
after[more[1]] = replace_once(after[more[1]],
    "union select 'profile-media',storage_path from private.agreement_photo_uploads_v5 where account_id=u and storage_path is not null",
    "union select 'profile-media',storage_path from private.agreement_photo_uploads_v5 where account_id=u and storage_path is not null\n  union select 'profile-media',storage_path from private.group_photo_uploads_v5 where account_id=u and storage_path is not null")

guard = """CREATE FUNCTION private.group_photo_storage_guard_v5() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $function$
declare a private.group_photo_uploads_v5;e private.closure_executions_v5;
begin
 if old.bucket_id<>'profile-media' or split_part(old.name,'/',2)<>'group-v5' then
  return case when tg_op='DELETE' then old else new end;end if;
 select * into a from private.group_photo_uploads_v5 where storage_path=old.name;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if tg_op='UPDATE' then
  if (to_jsonb(new)-array['last_accessed_at']) is distinct from (to_jsonb(old)-array['last_accessed_at'])
  then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
 select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c
  on c.generation=x.generation and c.account_id=x.account_id
 where x.account_id=a.account_id and x.state='EXECUTING' and c.kind='STORAGE_DELETE'
  and c.state='DISPATCHED' and c.bucket=old.bucket_id and c.object_path=old.name;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 perform private.closure_assert_current_v5(e);
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
 if private.closure_erasure_media_protected_v5(a.account_id,old.name)
 then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return old;
end $function$;
REVOKE ALL ON FUNCTION private.group_photo_storage_guard_v5() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER group_photo_storage_guard_v5 BEFORE UPDATE OR DELETE ON storage.objects
 FOR EACH ROW EXECUTE FUNCTION private.group_photo_storage_guard_v5();"""

def catalog(add: bool) -> str:
    if add:
        return """do $catalog$ begin
 update private.closure_dataset_catalog_v5 set relations=array_append(relations,'private.group_photo_uploads_v5')
 where data_class='MEDIA_OBJECTS' and not('private.group_photo_uploads_v5'=any(relations));
 if not found then raise exception 'GROUP_PHOTO_MEDIA_CLASS_NOT_READY';end if;
end $catalog$;"""
    return """do $catalog$ begin
 update private.closure_dataset_catalog_v5 set relations=array_remove(relations,'private.group_photo_uploads_v5')
 where data_class='MEDIA_OBJECTS' and 'private.group_photo_uploads_v5'=any(relations);
 if not found then raise exception 'GROUP_PHOTO_MEDIA_CLASS_NOT_READY';end if;
end $catalog$;"""

forward = """-- MB-07 group photo privacy delta, after AI-04 and group_photo_v5.
-- SOURCE_ONLY: R10 source/erasure/export digests and final retention policy must be resealed in an integrated LAB package.
do $source_only$ begin raise exception 'GROUP_PHOTO_PRIVACY_SOURCE_ONLY';end $source_only$;
begin;
""" + "\n\n".join(after.values()) + "\n\n" + guard + "\n\n" + catalog(True) + "\ncommit;\n"
rollback = """-- MB-07 empty-data rollback; follow the group photo rollback only after this one.
do $source_only$ begin raise exception 'GROUP_PHOTO_PRIVACY_ROLLBACK_SOURCE_ONLY';end $source_only$;
begin;
do $empty$ begin
 if exists(select 1 from private.group_photo_uploads_v5) then raise exception 'GROUP_PHOTO_PRIVACY_ROLLBACK_HAS_DATA';end if;
end $empty$;
""" + catalog(False) + "\nDROP TRIGGER group_photo_storage_guard_v5 ON storage.objects;\nDROP FUNCTION private.group_photo_storage_guard_v5();\n" + "\n\n".join(before.values()) + "\ncommit;\n"
OUT.write_text(forward, encoding="utf-8", newline="\n")
ROLLBACK.write_text(rollback, encoding="utf-8", newline="\n")
print(f"{OUT.relative_to(ROOT)} {OUT.stat().st_size} bytes")
print(f"{ROLLBACK.relative_to(ROOT)} {ROLLBACK.stat().st_size} bytes")
