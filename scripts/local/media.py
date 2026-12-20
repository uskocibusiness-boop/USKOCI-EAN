"""Loopback-only media test and bounded clean-up. No supplied object names or user data."""
import argparse
import hashlib
import http.client
import json
import math
import re
import secrets
import struct
import tempfile
import uuid
import wave
from pathlib import Path

from runtime import (
    HERE, ROOT, STATE, inspect_services, operation, preflight, require, run, safe_main, service,
)

BUCKET = "uskoci-media"
STORAGE = "/storage/v1/object/" + BUCKET
UUID = r"[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}"
OBJECT = UUID + r"\.(jpg|m4a)"


def psql(sql):
    argv = ["docker","--context","desktop-linux","exec","-i",service("db"),"psql","-X","-w","-qAt",
            "-v","ON_ERROR_STOP=1","-h","127.0.0.1","-U","postgres","-d","postgres"]
    result = run(argv,data=sql.encode("utf-8"))
    require(result.returncode == 0, "Local media SQL check failed.")
    return result.stdout.decode().strip()


class API:
    def __init__(self, info):
        self.key = info["PUBLISHABLE_KEY"]
        self.service = info["SERVICE_ROLE_KEY"]

    def call(self, method, path, data=None, *, actor=None, admin=False, extra=None, expected=(200,), binary=False):
        require(path.startswith("/") and not path.startswith("//") and not (admin and actor), "Invalid request.")
        conn = http.client.HTTPConnection("127.0.0.1",57521,timeout=35)
        headers = {"apikey": self.service if admin else self.key}
        if actor or admin:
            headers["Authorization"] = "Bearer " + (self.service if admin else actor)
        if data is not None and not isinstance(data,bytes):
            headers["Content-Type"] = "application/json"
            data = json.dumps(data).encode("utf-8")
        try:
            conn.request(method,path,body=data,headers=headers | (extra or {}))
            response = conn.getresponse()
            body = response.read()
            require(response.status in expected, "Unexpected local response " + str(response.status) + " during " + path.split("/")[1])
            if binary:
                require("no-store" in (response.getheader("Cache-Control") or ""), "Missing no-store header.")
                return body
            return json.loads(body) if body and response.status < 300 else None
        finally:
            conn.close()

    def rpc(self, name, body, **options):
        return self.call("POST","/rest/v1/rpc/uskoci_"+name,body,**options)

    def commit(self, actor, op, params, req=None, **options):
        return self.rpc("commit",{"op":op,"body":params,"request_id":req or str(uuid.uuid4())},actor=actor,**options)

    def edge(self, actor, media, data=None, mime="image/jpeg", expected=(200,)):
        headers = {"x-media-op":"download" if data is None else "upload","x-media-id":media}
        if data is not None:
            headers["Content-Type"] = mime
        return self.call("POST","/functions/v1/media",data,actor=actor,extra=headers,expected=expected,
                         binary=(data is None and expected==(200,)))

    def remove(self, paths):
        require(len(paths)<=20 and all(re.fullmatch(OBJECT,p) for p in paths), "Unexpected object path.")
        if paths:
            self.call("DELETE",STORAGE,{"prefixes":paths},admin=True)


def purge(api, apply):
    if not apply:
        print("Expired drafts, due removals:",psql("""
          begin read only;
          select count(*) filter (where state in ('PENDING','READY') and expires_at <= now()),
                 count(*) filter (where state='REMOVED' and purge_after <= now() and purged_at is null)
            from private.media;
          rollback;"""))
        print("Read-only plan. Use purge --apply for one bounded batch.")
        return
    batch = api.rpc("media_service",{"action":"claim","body":{}},admin=True)
    require(isinstance(batch,list) and len(batch)<=20 and all(re.fullmatch(UUID,x["token"]) for x in batch),
            "Unexpected cleanup response.")
    api.remove([x["path"] for x in batch])
    result = api.rpc("media_service",{"action":"purged","body":{"batch":batch}},admin=True)
    require(result["purged"] == len(batch), "Cleanup not fully confirmed. A later run can retry.")
    print("Confirmed purged:",result["purged"])


def photo():
    # Minimal, generated 1x1 grayscale JPEG with one DC coefficient and EOB.
    def seg(marker, data):
        return bytes([255,marker]) + struct.pack(">H",len(data)+2) + data
    code = bytes([1]+[0]*16)
    return (b"\xff\xd8" + seg(219,bytes([0]+[1]*64)) + seg(192,bytes([8,0,1,0,1,1,1,17,0]))
            + seg(196,b"\0"+code) + seg(196,b"\x10"+code) + seg(218,bytes([1,1,0,0,63,0])) + b"?\xff\xd9")


def voice():
    # A synthesized sine wave, never a microphone or a file from the user's library.
    with tempfile.TemporaryDirectory(dir=STATE,prefix="voice-fixture-") as folder:
        base = Path(folder)
        with wave.open(str(base/"tone.wav"),"wb") as sound:
            sound.setnchannels(1)
            sound.setsampwidth(2)
            sound.setframerate(44100)
            sound.writeframes(b"".join(struct.pack("<h",int(1900*math.sin(330*2*math.pi*i/44100))) for i in range(44100)))
        target = base/"tone.m4a"
        target.touch()
        script = (HERE/"tone.ps1").read_text("utf-8")
        codec = run(["powershell.exe","-NoProfile","-NonInteractive","-Command",script],cwd=base)
        require(codec.returncode == 0 and target.stat().st_size > 500, "Local Windows AAC encoder unavailable.")
        program = ("import {readFileSync} from 'node:fs';"
                   "import {cleanVoice} from './supabase/functions/media/format.ts';"
                   "process.stdout.write(cleanVoice(readFileSync(0)).bytes)")
        cleaned = run(["node","--input-type=module","-e",program],cwd=ROOT,data=target.read_bytes())
        require(cleaned.returncode == 0 and cleaned.stdout,"Synthetic voice was not accepted.")
        return cleaned.stdout


def cleanup(api, accounts):
    for uid,address in accounts:
        require(re.fullmatch(UUID,uid) and re.fullmatch("media-proof-"+UUID+"@uskoci.test",address),
                "Unexpected synthetic account.")
        lookup = api.call("GET","/auth/v1/admin/users/"+uid,admin=True)
        require(lookup["id"]==uid and lookup["email"]==address, "Synthetic account no longer matches.")
        paths = psql(f"""begin read only;
          select object_path from private.media where owner_id='{uid}'; rollback;""").splitlines()
        api.remove(paths)
        # The generated user and its email must both match. Any unanticipated
        # parent reference aborts the transaction rather than cascading.
        psql(f"""begin;
          do $$
          declare a uuid := '{uid}';
          begin
            if not exists (select from auth.users where id=a and email='{address}') or exists (
              select from private.media m join storage.objects o
                on o.bucket_id='{BUCKET}' and o.name=m.object_path where m.owner_id=a
            ) then raise exception 'Cleanup not confirmed'; end if;
            update private.accounts set avatar_id=null where id=a;
            delete from private.media where owner_id=a;
            delete from public.changes where user_id=a;
            delete from private.preferences where user_id=a;
            delete from private.acceptances where user_id=a;
            delete from private.receipts where user_id=a;
            delete from private.rate_buckets where user_id=a;
            delete from private.accounts where id=a;
          end $$;
          commit;""")
        api.call("DELETE","/auth/v1/admin/users/"+uid,admin=True,expected=(200,204))


def integration(api):
    policies = api.rpc("markets",{})
    current = next((m for m in policies if m["id"]=="RS" and m["state"]=="TRIAL"),None)
    require(current is not None,"The local RS trial is required.")
    accounts = []
    image = photo()
    audio = voice()
    print("OK prepared fixtures")
    def signup(name):
        email = "media-proof-"+str(uuid.uuid4())+"@uskoci.test"
        password = secrets.token_urlsafe(32)
        created = api.call("POST","/auth/v1/admin/users",
                           {"email":email,"password":password,"email_confirm":True},admin=True)
        require(created["email"]==email,"Unexpected synthetic user.")
        accounts.append((created["id"],email))
        session = api.call("POST","/auth/v1/token?grant_type=password",{"email":email,"password":password})
        token = session["access_token"]
        api.commit(token,"account.accept",{"name":name,"market":"RS","language":"sr-Latn","agreed":True,
            "adult":True,"termsVersion":current["termsVersion"],"privacyVersion":current["privacyVersion"]})
        return token

    def prepare(token,kind,payload):
        body = {"kind":kind,"bytes":len(payload),"mime":"audio/mp4" if kind=="MESSAGE_VOICE" else "image/jpeg",
                "sha256":hashlib.sha256(payload).hexdigest()}
        req = str(uuid.uuid4())
        first = api.commit(token,"media.prepare",body,req)
        require(set(first)=={"id"} and re.fullmatch(UUID,first["id"]), "Unexpected upload receipt.")
        require(api.commit(token,"media.prepare",body,req)==first, "Receipt changed on retry.")
        return first["id"]

    def sample_avatar(item):
        # This loopback integration test has no model transport. Only this
        # invocation's first synthetic account and exact built-in photo qualify.
        uid,address = accounts[0]
        require(re.fullmatch(UUID,item) and re.fullmatch(UUID,uid)
                and re.fullmatch("media-proof-"+UUID+"@uskoci[.]test",address),"Invalid sample reference.")
        digest = hashlib.sha256(photo()).hexdigest()
        psql(f"""do $$ begin
          if exists(select from private.markets where state='LIVE')
            then raise exception 'Trial fixture only'; end if;
          insert into private.photo_reviews(owner_id,request_id,media_id,kind,sha256,policy,phase,reason,finished_at)
            select m.owner_id,gen_random_uuid(),m.id,m.kind,m.sha256,private.photo_policy(),'ALLOW','OK',clock_timestamp()
            from private.media m join auth.users u on u.id=m.owner_id
            where m.id='{item}' and m.owner_id='{uid}' and u.email='{address}' and m.state='READY'
              and m.kind='AVATAR' and m.sha256='{digest}';
          if not found then raise exception 'Unexpected test photo'; end if;
        end $$;""")
    denied = (400,401,403,404)
    try:
        alice,bob = signup("Proba Alfa"),signup("Proba Beta")
        print("OK synthetic accounts")
        item = prepare(alice,"AVATAR",image)
        api.edge(None,item,expected=(401,403))
        api.edge(bob,item,image,expected=(403,))
        api.edge(alice,item,image,mime="audio/mp4",expected=(415,))
        api.edge(alice,item,image[:-1]+b"?",expected=(422,))
        api.call("POST",STORAGE+"/"+item+".jpg",image,actor=alice,
                 extra={"Content-Type":"image/jpeg"},expected=denied)
        api.rpc("media_service",{"action":"claim","body":{}},actor=alice,expected=denied)
        print("OK denied guest, other account, wrong bytes, MIME, direct upload and maintenance")
        api.edge(alice,item,image)
        api.edge(alice,item,image)
        require(api.edge(alice,item)==image,"Image changed.")
        api.call("GET",STORAGE+"/"+item+".jpg",actor=alice,expected=denied)
        api.call("POST","/storage/v1/object/sign/"+BUCKET+"/"+item+".jpg",{"expiresIn":60},
                 actor=alice,expected=denied)
        api.call("GET","/storage/v1/object/public/"+BUCKET+"/"+item+".jpg",actor=bob,expected=denied)
        print("OK immutable upload, authenticated download and blocked direct links")
        api.commit(bob,"media.avatar",{"mediaId":item,"version":1},expected=denied)
        api.commit(alice,"media.avatar",{"mediaId":item,"version":1},expected=denied)
        sample_avatar(item)
        api.commit(alice,"media.avatar",{"mediaId":item,"version":1})
        require(api.edge(alice,item)==image,"Avatar unreadable.")
        api.edge(alice,item,image,expected=(403,))
        replacement = prepare(alice,"AVATAR",image)
        api.edge(alice,replacement,image)
        sample_avatar(replacement)
        api.commit(alice,"media.avatar",{"mediaId":replacement,"version":2})
        api.edge(alice,item,expected=(403,))
        api.commit(alice,"media.avatar",{"mediaId":None,"version":3})
        api.edge(alice,replacement,expected=(403,))
        print("OK old and withdrawn avatars denied")
        exif = image[:2] + b"\xff\xe1\x00\x08Exif\x00\x00" + image[2:]
        invalid = prepare(alice,"TASK_PHOTO",exif)
        api.edge(alice,invalid,exif,expected=(422,))
        api.commit(alice,"media.discard",{"mediaId":invalid})
        api.edge(alice,invalid,expected=(403,))
        print("OK metadata and abandoned upload denied")
        message = prepare(alice,"MESSAGE_VOICE",audio)
        api.edge(alice,message,audio,mime="audio/mp4")
        meta = api.rpc("read",{"op":"media.get","body":{"mediaId":message}},actor=alice)
        require(900 <= meta["durationMs"] <= 1200,"Unexpected voice duration.")
        require(api.edge(alice,message)==audio,"Audio changed.")
        api.edge(bob,message,expected=(403,))
        api.call("POST","/auth/v1/logout?scope=local",actor=alice,expected=(204,))
        api.edge(alice,message,expected=(401,403))
        print("OK AAC bytes, duration and revocation of a previously valid session")
    finally:
        cleanup(api,accounts)
        print("OK removed only synthetic media fixtures and test accounts")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest="action",required=True)
    modes.add_parser("test")
    modes.add_parser("purge").add_argument("--apply",action="store_true")
    args = parser.parse_args()
    preflight()
    with operation():
        api = API(inspect_services())
        if args.action=="test":
            integration(api)
        else:
            purge(api,args.apply)


if __name__ == "__main__":
    safe_main(main)
