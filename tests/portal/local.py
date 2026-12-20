"""Local-only OTP, browser, correspondence and closure proof.

Requires the isolated TRIAL stack and Python Playwright with Chromium.
Never pass an address, credentials, database URL or remote service.
"""
import http.client
import json
import re
import secrets
import sys
import time
import uuid
from urllib.parse import quote
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parents[2] / 'scripts/local'))
from media import API, UUID, psql
from runtime import preflight, operation, inspect_services, require, safe_main

def mail(path, params=None):
    conn = http.client.HTTPConnection("127.0.0.1",57524,timeout=10)
    try:
        data = json.dumps(params).encode() if params else None
        conn.request("DELETE" if params else "GET","/api/v1/"+path,data,{"Content-Type":"application/json"})
        response = conn.getresponse()
        result = response.read()
        require(response.status in (200,204),"Mail capture unavailable.")
        return json.loads(result) if result and not params else None
    finally:
        conn.close()

def code(address, seen):
    for _ in range(24):
        page = mail("search?query="+quote("to:"+address))
        for msg in page["messages"]:
            if msg["ID"] in seen or not any(x["Address"] == address for x in msg["To"]):
                continue
            seen.append(msg["ID"])
            item = mail("message/"+quote(msg["ID"],safe=""))
            match = re.search(r"<strong>([0-9]{6})</strong>",item["HTML"])
            require(match, "Missing verification code.")
            return match.group(1)
        time.sleep(0.3)
    raise RuntimeError("Code missing")

import subprocess
from playwright.sync_api import sync_playwright
from runtime import ROOT

def provision(api, market, users):
    address = "portal-proof-" + str(uuid.uuid4()) + "@uskoci.test"
    password = secrets.token_urlsafe(32)
    created = api.call("POST","/auth/v1/admin/users",dict(email=address,password=password,email_confirm=True),admin=True)
    uid = created["id"]
    require(created["email"] == address and re.fullmatch(UUID,uid),"Unexpected synthetic user.")
    users.append((uid,address))
    auth = api.call("POST","/auth/v1/token?grant_type=password",dict(email=address,password=password))
    require(auth["user"]["id"] == uid,"Incorrect local session.")
    api.commit(auth["access_token"],"account.accept",{
        "market":"RS","adult":True,"agreed":True,"language":"sr-Latn","name":"Test prava",
        "termsVersion":market["termsVersion"],"privacyVersion":market["privacyVersion"],
    })
    return uid, address

def tidy(api,user):
    uid,address = user
    require(re.fullmatch(UUID,uid) and re.fullmatch("portal-proof-"+UUID+"@uskoci.test",address),
            "Unexpected cleanup target.")
    match = api.call("GET","/auth/v1/admin/users/"+uid,admin=True)
    require(match["id"] == uid and match["email"] == address,"Synthetic identity changed.")
    psql(f"""begin;
      do $$
      declare a uuid:='{uid}';
      begin
        if not exists(select from auth.users where id=a and email='{address}')
          or exists(select from private.support_cases where owner_id=a and (assignee_id is not null or target_id is not null))
          or exists(select from private.support_events e join private.support_cases c on c.id=e.case_id
                    where c.owner_id=a and (e.actor_id<>a or e.media_id is not null))
          then raise exception 'Unexpected third party'; end if;
        delete from private.support_views where viewer_id=a and case_id in (select id from private.support_cases where owner_id=a);
        delete from private.support_events where actor_id=a and case_id in (select id from private.support_cases where owner_id=a);
        delete from private.support_cases where owner_id=a;
        delete from private.account_closures where user_id=a;
        delete from public.changes where user_id=a;
        delete from private.preferences where user_id=a;
        delete from private.acceptances where user_id=a;
        delete from private.receipts where user_id=a;
        delete from private.rate_buckets where user_id=a;
        delete from private.accounts where id=a;
      end $$;commit;""")
    api.call("DELETE","/auth/v1/admin/users/"+uid,admin=True,expected=(200,204))
    require(psql(f"""begin read only;
        select not exists(select from auth.users where id='{uid}')
          and not exists(select from private.accounts where id='{uid}');rollback;""") == "t",
            "Synthetic identity was not removed.")

def open_page(browser,origin,path,small):
    context = browser.new_context(locale="sr-Latn-RS",viewport={"width":360 if small else 1230,"height":820},
                                  service_workers="block")
    foreign,errors = [],[]
    def local(route):
        if route.request.url.startswith(origin+"/"):
            route.continue_()
        else:
            foreign.append(True)
            route.abort()
    context.route("**/*",local)
    page = context.new_page()
    page.on('pageerror',lambda _: errors.append(True))
    page.set_default_timeout(8500)
    result = page.goto(origin+"/prava/"+path)
    require(result.status==200 and "no-store" in result.headers.get("cache-control","") and
            "frame-ancestors 'none'" in result.headers.get("content-security-policy",""),"Portal headers.")
    page.locator("#send").wait_for()
    require(page.evaluate("document.documentElement.scrollWidth<=innerWidth"),"Page overflow.")
    return context,page,errors,foreign

def verify(page,address,seen):
    page.locator("#email").fill(address)
    page.locator("#send").click()
    page.locator("#code").wait_for()
    value = code(address,seen)
    page.locator("#code").fill(value)
    page.locator("#verify").click()

def session_end(context,page,errors,foreign):
    require(page.evaluate("localStorage.length===0 && sessionStorage.length===0") and not context.cookies(),
            "Unexpected browser persistence.")
    require(not errors and not foreign,"Browser error or attempted third-party request.")
    context.close()

def exercise(browser,api,origin,market,users,seen):
    no_js = browser.new_context(java_script_enabled=False,service_workers="block")
    fallback = no_js.new_page()
    fallback.goto(origin+"/prava/brisanje")
    require("portal@uskoci.test" in fallback.locator("noscript").inner_text(),"Missing manual contact.")
    no_js.close()
    first,addr = provision(api,market,users)
    context,page,errors,foreign = open_page(browser,origin,"privatnost",True)
    for lang in ["sr-Latn","sr-Cyrl","hr","bs","sl","sq","mk","en"]:
        page.locator("#language").select_option(lang)
        require(page.evaluate("document.documentElement.scrollWidth<=innerWidth && !document.body.innerText.includes('undefined')"),
            "Localization or horizontal layout failure.")
    page.locator("#language").select_option("sr-Latn")
    print("OK mobile_layout_languages_and_headers")
    verify(page,addr,seen)
    page.locator("#text").fill("Probni zahtev <b>bez oznaka</b>.")
    page.locator("#submit-message").click()
    item = page.get_by_role("button",name=re.compile(r"^U-[A-F0-9]{12}$"))
    item.wait_for()
    item.click()
    page.locator("article").wait_for()
    require(page.locator("article b").count()==0 and '<b>' in page.locator('article p').inner_text(),
        "Unescaped correspondence.")
    page.locator("#text").fill("Probna dopuna.")
    page.locator("#submit-message").click()
    item.wait_for()
    item.click()
    page.locator('article').nth(1).wait_for()
    require(psql(f"""begin read only;
      select (select count(*) from private.support_cases where owner_id='{first}')=1
        and (select count(*) from private.support_events where actor_id='{first}')=2; rollback;""")=="t",
        "Expected one case and a follow-up.")
    page.get_by_role("button",name="Odjavite se").click()
    page.locator("#send").wait_for()
    require(addr not in page.locator("body").inner_text(),"Logout leaked the address.")
    session_end(context,page,errors,foreign)
    print("OK verified_case_reply_logout")

    second,other = provision(api,market,users)
    context,page,errors,foreign = open_page(browser,origin,"brisanje",False)
    verify(page,other,seen)
    page.locator("#repeat").fill(addr)
    page.locator("#confirm").check()
    page.locator("#remove").click()
    page.locator("#status.error").wait_for()
    require(psql(f"""begin read only;select not exists(select from private.account_closures
      where user_id in ('{first}','{second}'));rollback;""")=="t","Wrong address allowed closure.")
    page.locator("#repeat").fill(other)
    attempts = []
    def lost_confirmation(route):
        if route.request.post_data_json.get("op") == "close":
            attempts.append(True)
            result = route.fetch()
            require(result.status == 200,"Synthetic closure request failed.")
            route.abort("connectionreset")
        else:
            route.continue_()
    page.route(origin+"/prava/rpc",lost_confirmation)
    page.locator("#remove").click()
    page.get_by_role("button",name="Proverite status").click()
    page.get_by_text("Zahtev za brisanje je primljen.",exact=True).wait_for()
    require(len(attempts)==1,"An uncertain closure was retried.")
    require(psql(f"""begin read only;
     select exists(select from private.account_closures where user_id='{second}')
       and exists(select from private.accounts where id='{first}' and status='ACTIVE')
       and exists(select from private.accounts where id='{second}' and status='CLOSING'); rollback;""")=="t",
        "Closure did not target exactly the verified account.")
    session_end(context,page,errors,foreign)
    print("OK owner_mismatch_lost_response_status_only")

def main():
    preflight()
    with operation():
        info = inspect_services()
        api = API(info)
        market = next((m for m in api.rpc("markets",{}) if m["id"]=="RS" and m["state"]=="TRIAL"),None)
        require(market and psql("""begin read only;
          select not exists(select from private.markets where state='LIVE') and
            not exists(select from private.support_agents where scope='PRIVACY' and revoked_at is null
               and expires_at>now()) and to_regprocedure('public.uskoci_rights(text,jsonb,uuid)') is not null;
          rollback;""")=="t","Local RS trial, portal migration and unused PRIVACY queue required.")
        seen,users = [],[]
        host = subprocess.Popen(["node","tests/portal/host.mjs"],cwd=ROOT,stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,text=True)
        try:
            host.stdin.write(info["PUBLISHABLE_KEY"]+"\n")
            host.stdin.flush()
            origin=host.stdout.readline().strip()
            require(re.fullmatch(r"http://127[.]0[.]0[.]1:[0-9]{1,5}",origin),"Private host unavailable.")
            with sync_playwright() as pw:
                browser = pw.chromium.launch(headless=True,args=["--disable-background-networking","--no-first-run"])
                try:
                    exercise(browser,api,origin,market,users,seen)
                finally:
                    browser.close()
        finally:
            host.stdin.close()
            try:
                host.wait(timeout=4)
            except subprocess.TimeoutExpired:
                host.kill()
                host.wait()
            try:
                if seen: mail("messages",dict(IDs=seen))
            finally:
                for user in users:
                    tidy(api,user)
            print("OK synthetic_users_mail_and_portal_removed")

if __name__ == "__main__":
    safe_main(main)
