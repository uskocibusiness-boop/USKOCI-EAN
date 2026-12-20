"""End-to-end media contract for the isolated Windows development stack.

No arguments, remote URLs, existing users or uploaded files. All UUIDs,
addresses, passwords, sessions and media come from this invocation.
"""
from pathlib import Path
import hashlib
import json
import re
import secrets
import sys
import uuid

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts/local"))
from media import API, BUCKET, STORAGE, UUID, cleanup, photo, psql, voice
from runtime import ROOT, WORK, inspect_services, operation, preflight, require, safe_main

DENIED = (400, 401, 403, 404)


def identifier():
    return str(uuid.uuid4())


def signup(api, market, users, name):
    address = f"media-proof-{identifier()}@uskoci.test"
    password = secrets.token_urlsafe(32)
    created = api.call("POST", "/auth/v1/admin/users", {
        "email": address, "password": password, "email_confirm": True,
    }, admin=True)
    uid = created["id"]
    require(created["email"] == address and re.fullmatch(UUID, uid), "Unexpected new test account.")
    users.append((uid, address))
    response = api.call("POST", "/auth/v1/token?grant_type=password", {"email": address, "password": password})
    require(response["user"]["id"] == uid, "Unexpected test session.")
    token = response["access_token"]
    api.commit(token, "account.accept", {
        "name": name, "market": "RS", "language": "sr-Latn", "adult": True, "agreed": True,
        "termsVersion": market["termsVersion"], "privacyVersion": market["privacyVersion"],
    })
    return token


def guard(users):
    require(len(users) == 3 and len(set(users)) == 3, "Expected three new test identities.")
    require(all(re.fullmatch(UUID, uid) and re.fullmatch("media-proof-" + UUID + "@uskoci[.]test", email)
                for uid, email in users), "Invalid test identities.")
    identities = ",".join(f"('{uid}'::uuid,'{email}')" for uid, email in users)
    return f"""
      if exists(select from private.markets where state='LIVE')
         or (select count(*) from auth.users where (id,email) in ({identities}))<>3
        then raise exception 'Trial accounts required'; end if;
    """


def seed(users, ids, listing):
    # A pre-filled task is never open for applications or publication
    # matching. Private messages still use the normal authenticated RPCs.
    check = guard(users)
    host, member, _ = (pair[0] for pair in users)
    draft, job, thread, agreement = ids
    require(re.fullmatch(UUID, listing), "Invalid listing photo.")
    sample_digest = hashlib.sha256(photo()).hexdigest()
    psql(f"""begin;
      do $$ begin
        {check}
        -- Positive fixture for this exact synthetic attachment. No model call.
        insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,reason,finished_at)
          select m.owner_id,gen_random_uuid(),m.id,m.kind,m.sha256,private.photo_policy(),'ALLOW','OK',clock_timestamp()
          from private.media m where m.id='{listing}' and m.owner_id='{host}' and m.kind='TASK_PHOTO'
            and m.sha256='{sample_digest}' and m.state='READY';
        if not found then raise exception 'Unexpected listing fixture'; end if;
        perform private.attach_media('{host}','{listing}','TASK_PHOTO');
        insert into private.drafts(id,owner_id,kind,market,stage,result_id)
          values('{draft}','{host}','NEED','RS','PUBLISHED','{job}');
        insert into private.jobs(id,owner_id,draft_id,state,market,service_id,mode,title,description,
          people,free_slots,currency,price_mode,price_minor,basis,zone,time_kind,closes_at,public_point,media_ids)
          values('{job}','{host}','{draft}','FILLED','RS','a1300000-0000-4000-8000-000000000005','ON_SITE',
            'Probni zidovi','Provera priloga',1,'{{}}','RSD','MY_PRICE',10000,'TOTAL','Europe/Belgrade',
            'FLEXIBLE','infinity',extensions.st_geogfromtext('POINT(19.83 45.25)'),array['{listing}'::uuid]);
        insert into private.applications(id,job_id,worker_id,capacity,covers,amount,minimum_amount,basis)
          values('{thread}','{job}','{member}','PRIVATE',1,10000,10000,'TOTAL');
        insert into private.agreements(id,application_id,job_id,owner_id,worker_id,assigned_slots,amount)
          values('{agreement}','{thread}','{job}','{host}','{member}','{{1}}',10000);
        update private.applications set state='SELECTED' where id='{thread}' and job_id='{job}';
        if exists(select from private.publication_matches where job_id='{job}')
          then raise exception 'Unexpected publication'; end if;
      end $$;
      commit;""")


def unseed(users, ids):
    # No reset or cascade over other users. Unexpected references stop the
    # transaction before any of the synthetic accounts can be removed.
    check = guard(users)
    host, member, outside = (pair[0] for pair in users)
    draft, job, thread, agreement = ids
    psql(f"""begin;
      do $$ begin
        {check}
        if not exists (select from private.agreements where id='{agreement}' and job_id='{job}'
            and owner_id='{host}' and worker_id='{member}' and application_id='{thread}')
          then raise exception 'Unexpected contract'; end if;
        delete from private.alert_events where recipient_id in ('{host}','{member}','{outside}');
        delete from private.blocks where by_user='{member}' and blocked_user='{host}';
        delete from private.posts where thread_id='{thread}' and author_id in ('{host}','{member}');
        delete from private.threads where job_id='{job}' and id in ('{thread}','{job}');
        delete from private.agreements where id='{agreement}' and owner_id='{host}' and worker_id='{member}';
        delete from private.applications where id='{thread}' and job_id='{job}' and worker_id='{member}';
        delete from private.jobs where id='{job}' and owner_id='{host}' and draft_id='{draft}';
        delete from private.drafts where id='{draft}' and owner_id='{host}';
      end $$;
      commit;""")


def prepare(api, actor, kind, payload, req=None):
    mime = "audio/mp4" if kind == "MESSAGE_VOICE" else "image/jpeg"
    params = {"kind":kind, "bytes":len(payload), "mime":mime, "sha256":hashlib.sha256(payload).hexdigest()}
    req = req or identifier()
    first = api.commit(actor, "media.prepare", params, req)
    require(set(first) == {"id"} and re.fullmatch(UUID, first["id"]), "Unexpected new media receipt.")
    require(api.commit(actor, "media.prepare", params, req) == first, "Unstable prepare receipt.")
    api.commit(actor, "media.prepare", params | {"bytes":len(payload)+1}, req, expected=DENIED)
    return first["id"]


def check_object(api, actor, attachment, body, path):
    require(api.edge(actor, attachment) == body, "Download bytes changed.")
    api.call("GET", STORAGE + "/" + path, actor=actor, expected=DENIED)
    api.call("GET", "/storage/v1/object/public/" + BUCKET + "/" + path, actor=actor, expected=DENIED)
    api.call("POST", "/storage/v1/object/sign/" + BUCKET + "/" + path, {"expiresIn":60},
             actor=actor, expected=DENIED)
    rows = api.call("POST", "/storage/v1/object/list/" + BUCKET, {"prefix":path}, actor=actor, expected=(200,*DENIED))
    require(not rows, "Direct listing disclosed a private object.")


def cleanup_contract(api, users, attachments):
    # A normal claim processes a shared queue. Use one repeatable snapshot,
    # and call it only if every eligible row was created by this invocation.
    check = guard(users)
    host = users[0][0]
    require(all(re.fullmatch(UUID, path) for path in attachments), "Invalid cleanup receipt.")
    keys = ",".join(f"'{item}'" for item in attachments)
    result = psql(f"""
      begin isolation level repeatable read;
      do $$ begin
        {check}
        if (select count(*) from private.media where owner_id='{host}' and id in ({keys})
            and state='REMOVED' and purge_after>now())<>{len(attachments)}
          then raise exception 'Missing grace period'; end if;
      end $$;
      select not exists(select from private.media m where
        (m.state in ('PENDING','READY') and m.expires_at<=now())
        or (m.state='REMOVED' and m.purged_at is null and m.purge_after<=now())
        or (m.state='REMOVED' and m.purged_at is not null and exists(
            select from storage.objects s where s.bucket_id='{BUCKET}' and s.name=m.object_path))) safe
        \\gset
      \\if :safe
        update private.media set purge_after=now()-interval '1 second'
          where id in ({keys}) and owner_id='{host}' and state='REMOVED';
        select gateway.media_service('claim','{{}}');
      \\else
        select 'busy';
      \\endif
      commit;""")
    if result == "busy":
        print("Deferred shared claim: another fixture is eligible. Only local fixture cleanup will run.")
        return False
    batch = json.loads(result)
    require(len(batch) == len(attachments) and {x["path"] for x in batch} == set(attachments.values())
            and all(re.fullmatch(UUID, x["token"]) for x in batch), "Unexpected claim set.")

    def confirm(rows, count):
        current = api.rpc("media_service", {"action":"purged", "body":{"batch":rows}}, admin=True)
        require(current == {"purged":count}, "Unexpected storage removal confirmation.")

    # A receipt is ineffective while a live object remains. Once removed,
    # both the exact object name and the claim marker have to match.
    confirm(batch, 0)
    api.remove([item["path"] for item in batch])
    confirm([{"path":item["path"], "token":identifier()} for item in batch], 0)
    confirm(batch, len(batch))
    confirm(batch, 0)
    for path in attachments.values():
        api.call("GET", STORAGE + "/" + path, admin=True, expected=(400,404))
    print("OK bounded Storage deletion, delayed confirmation, invalid and replayed markers")
    return True


def conversation(api, users, ids, host, member, outsider, image, audio, listing):
    thread = ids[2]
    require(api.rpc("read", {"op":"messages.thread", "body":{"id": thread}}, actor=host)["writable"],
            "Missing private conversation.")
    api.rpc("read", {"op":"messages.thread", "body":{"id": thread}}, actor=outsider, expected=DENIED)
    sent = []
    for actor, peer, kind, payload, mime, suffix in (
        (host,member,"MESSAGE_PHOTO",image,"image/jpeg",".jpg"),
        (member,host,"MESSAGE_VOICE",audio,"audio/mp4",".m4a"),
    ):
        item = prepare(api, actor, kind, payload)
        path = item + suffix
        api.edge(peer, item, expected=(403,))
        api.edge(outsider, item, payload, mime, expected=(403,))
        api.edge(actor, item, payload[:-1], mime, expected=(422,))
        if kind == "MESSAGE_PHOTO":
            # Simulate a transport break between Storage insert and DB accept.
            api.call("POST", STORAGE + "/" + path, payload, admin=True,
                     extra={"Content-Type":mime, "x-upsert":"false", "Cache-Control":"no-store"})
            api.edge(actor, item, expected=(403,))
        require(api.edge(actor, item, payload, mime) == {"id":item}, "Upload recovery failed.")
        require(api.edge(actor, item, payload, mime) == {"id":item}, "Upload retry failed.")
        api.edge(peer, item, expected=(403,))
        api.edge(outsider, item, expected=(403,))
        sent.append(item)
        fields = {"id":thread, "kind":kind, "mediaId":item}
        api.commit(peer, "messages.send", fields, expected=DENIED)
        wrong = "MESSAGE_VOICE" if kind == "MESSAGE_PHOTO" else "MESSAGE_PHOTO"
        api.commit(actor, "messages.send", fields | {"kind":wrong}, expected=DENIED)
        req = identifier()
        message = api.commit(actor, "messages.send", fields, req)
        require(api.commit(actor, "messages.send", fields, req) == message, "Send retry changed the message.")
        api.commit(actor, "messages.send", fields, expected=DENIED)
        api.commit(actor, "media.discard", {"mediaId":item}, expected=DENIED)
        api.edge(actor, item, payload, mime, expected=(403,))
        check_object(api, peer, item, payload, path)
        require(api.edge(actor, item) == payload, "Author download changed.")
        api.edge(outsider, item, expected=(403,))
        metadata = api.rpc("read", {"op":"media.get", "body":{"mediaId":item}}, actor=peer)
        require(metadata["state"] == "ATTACHED" and metadata["kind"] == kind and metadata["bytes"] == len(payload)
                and not {"sha256","path","objectPath","ownerId"} & metadata.keys(), "Unexpected peer metadata.")
        if suffix == ".m4a":
            require(900 <= metadata["durationMs"] <= 1200, "Unexpected recording length.")
        print("OK", kind, "private staging, retry, attachment, authorized download, no outsider or Storage bypass")
    inbox = api.rpc("read", {"op":"messages.thread", "body":{"id":thread}}, actor=member)
    require([entry["mediaId"] for entry in inbox["posts"]] == sent[::-1], "Duplicate or missing attachment.")
    api.commit(member, "account.block", {"userId": users[0][0]})
    api.edge(member, listing, expected=(403,))
    api.edge(member, sent[0], expected=(403,))
    api.edge(host, sent[1], expected=(403,))
    api.rpc("read", {"op":"messages.thread", "body":{"id":thread}}, actor=member, expected=DENIED)
    api.commit(member, "account.unblock", {"userId": users[0][0]})
    require(api.edge(member, sent[0]) == image and api.edge(host, sent[1]) == audio, "Unblock did not restore access.")
    api.call("POST", "/auth/v1/logout?scope=local", actor=member, expected=(204,))
    api.edge(member, sent[0], expected=(401,403))
    api.edge(member, sent[1], expected=(401,403))
    print("OK cross-user block, unblock, session revocation and exactly two delivered attachments")


def trial(api):
    market = next((m for m in api.rpc("markets", {}) if m["id"] == "RS" and m["state"] == "TRIAL"), None)
    require(market is not None, "The local RS trial is required.")
    require(psql("select not exists(select from private.markets where state='LIVE');") == "t",
            "Trial-only stack required.")
    image, audio = photo(), voice()
    users = []
    ids = [identifier() for _ in range(4)]
    seeded = False
    claimed = False
    try:
        host = signup(api, market, users, "Proba Medija")
        member = signup(api, market, users, "Proba Priloga")
        outsider = signup(api, market, users, "Proba Pristupa")
        listing = prepare(api, host, "TASK_PHOTO", image)
        api.edge(host, listing, image)
        api.edge(member, listing, expected=(403,))
        seed(users, ids, listing)
        seeded = True
        check_object(api, member, listing, image, listing + ".jpg")
        api.edge(outsider, listing, expected=(403,))
        print("OK three synthetic accounts, private task photo for members only, no publication matching")
        conversation(api, users, ids, host, member, outsider, image, audio, listing)
        # Only a byte-for-byte match may recover a previously inserted object.
        conflict = prepare(api, host, "SUPPORT_PHOTO", image)
        path = conflict + ".jpg"
        api.call("POST", STORAGE + "/" + path, image[:-1] + b"?", admin=True,
                 extra={"Content-Type":"image/jpeg", "x-upsert":"false", "Cache-Control":"no-store"})
        api.edge(host, conflict, image, expected=(409,))
        api.edge(host, conflict, expected=(403,))
        api.edge(outsider, conflict, expected=(403,))
        api.commit(host, "media.discard", {"mediaId":conflict})
        print("OK mismatched object not overwritten, not accepted and inaccessible")
        withdrawn = {conflict:path}
        for kind, binary, mime, suffix in (("TASK_PHOTO",image,"image/jpeg",".jpg"),
                                           ("MESSAGE_VOICE",audio,"audio/mp4",".m4a")):
            prepare_request = identifier()
            item = prepare(api, host, kind, binary, prepare_request)
            api.edge(host, item, binary, mime)
            api.commit(outsider, "media.discard", {"mediaId":item}, expected=DENIED)
            req = identifier()
            api.commit(host, "media.discard", {"mediaId":item}, req)
            api.commit(host, "media.discard", {"mediaId":item}, req)
            require(prepare(api, host, kind, binary, prepare_request) == item, "Lost original receipt.")
            api.edge(host, item, expected=(403,))
            api.edge(host, item, binary, mime, expected=(403,))
            withdrawn[item] = item + suffix
        print("OK withdrawn JPEG and AAC inaccessible to previous owner")
        claimed = cleanup_contract(api, users, withdrawn)
    finally:
        if seeded:
            unseed(users, ids)
        cleanup(api, users)
        if users:
            account_ids = ",".join(f"'{uid}'" for uid, _ in users)
            require(psql(f"""select not exists(select from auth.users where id in ({account_ids}))
               and not exists(select from private.accounts where id in ({account_ids}))
               and not exists(select from private.media where owner_id in ({account_ids}));""") == "t",
                    "Test account cleanup incomplete.")
        print("OK test-only conversation, task, media, rows and sessions removed")
    require(claimed, "Isolated claim was deferred. Repeat when the shared queue is clear.")


def main():
    require(len(sys.argv) == 1, "No arguments accepted.")
    preflight()
    with operation():
        api = API(inspect_services())
        for rel in ("media/index.ts","media/server.ts","media/format.ts","_shared/deadline.ts"):
            require((ROOT/"supabase/functions"/rel).read_bytes() == (WORK/"supabase/functions"/rel).read_bytes(),
                    "The running local media sources need to be synchronized.")
        trial(api)


if __name__ == "__main__":
    safe_main(main)
