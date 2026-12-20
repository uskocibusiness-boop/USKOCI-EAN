"""Manage the isolated Windows development stack. No hosted target or automatic application migrations."""
from __future__ import annotations

import argparse
import hashlib
import http.client
import json
import platform
import re
import secrets
import subprocess
import time
import tomllib
from pathlib import Path

from runtime import (
    API, BASE, BRIDGE, CLI, CLI_LABEL, GATE, HERE, LABEL, MAIL, NET, PORTS, PROJECT, PROXY,
    ROOT, STATE, WORK, LocalError, cli, docker, inspect_gate, inspect_networks,
    inspect_services, no_link, operation, preflight, require, run, safe_main, service, check_paths,
)

CONFIG = ROOT / "supabase/config.toml"
FUNCTIONS = WORK / "supabase/functions"
SOURCES = ROOT / "supabase/functions"
EXCLUDE = "studio,postgres-meta,imgproxy,logflare,vector,supavisor"


def create_state():
    check_paths()
    own = STATE / "project.id"
    no_link(own)
    if STATE.exists() and any(STATE.iterdir()):
        require((own.is_file() and own.read_text("utf-8") == PROJECT)
                or ((STATE/"run.json").is_file() and (WORK/"supabase/config.toml").is_file()),
                "Use an empty dedicated state directory or resume the same project.")
    STATE.mkdir(parents=True,exist_ok=True)
    # Only our own private runtime directory receives this ACL. Never apply it to the source tree.
    command = "[System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value"
    sid = run(["pwsh","-NoProfile","-NonInteractive","-Command",command]).stdout.decode().strip()
    require(re.fullmatch(r"S-1-\d+(-\d+)+",sid), "Windows account unavailable.")
    result = run(["icacls.exe",str(STATE),"/inheritance:r","/grant:r",
                  "*" + sid + ":(OI)(CI)F","*S-1-5-18:(OI)(CI)F"])
    require(result.returncode == 0, "Could not restrict local state.")
    if not own.exists():
        own.write_text(PROJECT,encoding="utf-8")


def local_settings():
    volume = docker("volume","ls","-q","--filter","name=^"+service("db")+"$")
    if volume:
        require(volume == service("db") and
                docker("volume","inspect","--format",'{{index .Labels "com.supabase.cli.project"}}',volume) == PROJECT,
                "The existing volume has an unknown owner.")
        require((STATE / "run.json").is_file() and (WORK/"supabase/signing_keys.json").is_file(),
                "Missing private state for existing database. Restore it before starting.")
    if not (STATE / "run.json").exists():
        with (STATE / "run.json").open("x",encoding="utf-8") as out:
            json.dump({"SUPABASE_AUTH_JWT_SECRET":secrets.token_urlsafe(46),
                       "SUPABASE_DB_PASSWORD":secrets.token_urlsafe(36)},out)
    require(not (WORK/"supabase/migrations").exists(), "Permanent workdir may not contain migrations.")
    require(not (WORK/"supabase/seed.sql").exists(), "Unexpected seed file.")


def config():
    no_link(CONFIG)
    raw = CONFIG.read_text("utf-8")
    parsed = tomllib.loads(raw)
    require(parsed["project_id"] == PROJECT
            and (parsed["api"]["port"],parsed["db"]["port"],parsed["local_smtp"]["port"]) == PORTS
            and parsed["db"]["seed"]["enabled"] is False and not parsed.get("remotes")
            and parsed["auth"]["email"]["require_current_password"] is True
            and parsed["auth"]["email"]["enable_confirmations"] is True, "Unexpected local configuration.")
    runtime = raw.replace("[auth]\n",'[auth]\nsigning_keys_path = "./signing_keys.json"\n',1)
    for name, settings in parsed.get("functions",{}).items():
        require(re.fullmatch(r"[A-Za-z0-9_-]+",name) and settings.get("verify_jwt") is True,
                "Expected an authenticated function.")
        if not (FUNCTIONS/name/"index.ts").exists():
            runtime = re.sub(r"(?ms)^\[functions\." + re.escape(name) + r"\].*?(?=^\[|\Z)", "", runtime)
    # Generate the same multilingual templates for Mailpit and hosted Auth.
    # No SMTP password or template content is read from the invoking shell.
    result = run(["node", str(HERE.parent / "mail" / "emit.mts")], cwd=ROOT)
    require(result.returncode == 0, "Mail renderer failed.")
    messages = json.loads(result.stdout)
    kinds = {"confirmation","magic_link","recovery","email_change","invite","reauthentication"}
    notices = {"password_changed_notification", "email_changed_notification"}
    require(set(messages) == kinds | notices, "Incomplete Auth templates.")
    folder = WORK / "scripts" / "local"
    no_link(folder.parent)
    no_link(folder)
    folder.mkdir(parents=True, exist_ok=True)
    for name, message in messages.items():
        path = folder / (name + ".html")
        no_link(path)
        path.write_bytes(message["html"].encode("utf-8"))
        if name in notices:
            runtime += "\n[auth.email.notification." + name.removesuffix("_notification") + "]\nenabled = true\n"
        else:
            runtime += "\n[auth.email.template." + name + "]\n"
        runtime += "subject = " + json.dumps(message["subject"], ensure_ascii=False) + "\n"
        runtime += 'content_path = "./scripts/local/' + path.name + '"\n'
    (WORK/"supabase/config.toml").write_text(runtime,encoding="utf-8")
    if not (WORK/"supabase/signing_keys.json").exists():
        cli("gen","signing-key","--algorithm","ES256","--append")
    cli("config","validate")


def setup_networks():
    existing = set(docker("network","ls","--format","{{.Name}}").splitlines())
    for name,options in [(NET,["--internal"]),(BRIDGE,[])]:
        if name not in existing:
            docker("network","create",*options,"--label",LABEL+"="+PROJECT,
                   "--opt","com.docker.network.bridge.host_binding_ipv4=127.0.0.1",name)
    inspect_networks()


def setup_gate():
    cfg = STATE / "bridge.cfg"
    source = HERE / "bridge.cfg"
    if docker("ps","-aq","--filter","name=^/"+GATE+"$"):
        require(cfg.read_bytes().replace(b"\r",b"") == source.read_bytes().replace(b"\r",b""),
                "Unexpected local port map.")
        if not inspect_gate(running=False):
            docker("start",GATE)
    else:
        cfg.write_bytes(source.read_bytes())
        if run(["docker","--context","desktop-linux","image","inspect","--format","{{.Id}}",PROXY]).returncode:
            docker("pull","--quiet",PROXY,timeout=600)
        mapping = [arg for p in PORTS for arg in ("--publish",f"127.0.0.1:{p}:{p}/tcp")]
        cid = docker("create","--name",GATE,"--label",LABEL+"="+PROJECT,
                     "--network",BRIDGE,"--memory=96m","--cpus=1","--cap-drop=ALL",
                     "--read-only","--security-opt=no-new-privileges","--log-driver=none",
                     "--mount","type=bind,source="+str(cfg)+",target=/usr/local/etc/haproxy/haproxy.cfg,readonly",
                     *mapping,PROXY)
        docker("network","connect",NET,cid)
        docker("start",cid)
    inspect_gate()


def private_listeners():
    code = ("$p=@(Get-NetTCPConnection -State Listen -LocalPort 57521,57522,57524 -ErrorAction Stop);"
            "if($p.Count -ne 3 -or ($p | Where-Object LocalAddress -ne '127.0.0.1')){exit 3}")
    res = run(["pwsh","-NoProfile","-NonInteractive","-Command",code])
    require(res.returncode == 0, "Windows listeners are not loopback-only.")


def deploy_files():
    """Only source files explicitly mirrored to this project's private mount are eligible for cleanup."""
    permitted = {".ts",".tsx",".js",".mjs",".json",".jsonc",".wasm"}
    no_link(SOURCES.parent)
    no_link(SOURCES)
    FUNCTIONS.mkdir(parents=True,exist_ok=True)
    marker = STATE / "functions.json"
    prior = json.loads(marker.read_bytes()) if marker.exists() else {}
    current = {}
    modified = False
    for path in SOURCES.rglob("*"):
        rel = path.relative_to(SOURCES)
        if any(name.startswith(".") or name in {"node_modules","vendor","__tests__"} for name in rel.parts):
            continue
        if path.suffix.lower() not in permitted:
            continue
        for leaf in [path,*path.parents]:
            if leaf == SOURCES:
                break
            no_link(leaf)
        require(path.is_file(), "Unexpected function source.")
        dest = FUNCTIONS / rel
        no_link(dest)
        dest.parent.mkdir(parents=True,exist_ok=True)
        require(dest.resolve().is_relative_to(FUNCTIONS.resolve()),"Invalid local function destination.")
        blob = path.read_bytes()
        current[rel.as_posix()] = hashlib.sha256(blob).hexdigest()
        if not dest.exists() or dest.read_bytes() != blob:
            dest.write_bytes(blob)
            modified = True
    for rel in prior.keys() - current.keys():
        stale = FUNCTIONS / rel
        no_link(stale)
        require(stale.resolve().is_relative_to(FUNCTIONS.resolve()) and stale.suffix in permitted,
                "Invalid mirror entry.")
        if stale.exists():
            require(hashlib.sha256(stale.read_bytes()).hexdigest() == prior[rel],
                    "Manually edited function mirror.")
            stale.unlink()
            modified = True
    marker.write_text(json.dumps(current,sort_keys=True),encoding="utf-8")
    return modified, {p.split("/")[0] for p in current if p.count("/") == 1 and p.endswith("/index.ts")
                      and not p.startswith("_")}


def registered():
    edge = service("edge_runtime")
    # Retrieve the route manifest only. Never print Docker environment variables.
    fmt = ('{{range .Config.Env}}{{if eq (index (split . "=") 0) '
           '"SUPABASE_INTERNAL_FUNCTIONS_CONFIG"}}{{.}}{{end}}{{end}}')
    response = docker("inspect","--format",fmt,edge)
    manifest = json.loads(response.partition("=")[2] or "{}")
    require(all(k.startswith("_") or entry["verifyJWT"] is True for k,entry in manifest.items()),
            "An Edge function lacks JWT verification.")
    return set(manifest)


def serve_once(edge, old, required):
    # Resolve the pinned Windows executable so the process we stop is only our
    # watcher. Stopping a .cmd wrapper instead would leave its child running.
    exe = CLI
    if CLI.suffix.lower() == ".cmd":
        arch = "arm64" if platform.machine().lower() == "arm64" else "x64"
        exe = CLI.parent.parent / f"@supabase/cli-windows-{arch}/bin/supabase.exe"
    no_link(exe)
    require(exe.is_file() and run([str(exe),"--version"]).stdout.strip() == b"3.7.0",
            "Set USKOCI_SUPABASE_CLI to the pinned Supabase executable.")
    settings = json.loads((STATE / "run.json").read_bytes())
    proc = subprocess.Popen(
        [str(exe),"functions","serve","--network-id",NET,"--workdir",str(WORK),"--agent=no"],
        env=BASE | settings,cwd=WORK,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,creationflags=subprocess.CREATE_NO_WINDOW)
    try:
        deadline = time.monotonic() + 120
        while time.monotonic() < deadline:
            time.sleep(1)
            if proc.poll() is not None and proc.returncode:
                raise LocalError("Local Edge launcher failed.")
            probe = run(["docker","--context","desktop-linux","inspect","--format","{{.Id}} {{.State.Running}}",edge])
            if probe.returncode == 0 and probe.stdout.decode().strip() != old+" true":
                if probe.stdout.strip().endswith(b"true") and registered() == required:
                    return
        raise LocalError("Edge registration timed out.")
    finally:
        # Detached Docker service remains. An orphan watcher would replace the
        # container during unrelated changes and race a later sync.
        if proc.poll() is None:
            proc.terminate()
        proc.wait(timeout=20)


def sync():
    inspect_services()
    db_id = docker("inspect","--format","{{.Id}}",service("db"))
    edge = service("edge_runtime")
    routes_before = registered()
    old = docker("inspect","--format","{{.Id}}",edge)
    modified, routes = deploy_files()
    config()
    require(routes, "No product Edge entry points to serve yet.")
    required = set(routes)
    if required != routes_before:
        # The CLI bakes the route manifest into the Edge container. A Docker restart alone cannot add a route.
        # The supported functions launcher replaces only Edge, on the same isolated internal network.
        serve_once(edge,old,required)
    elif modified:
        if docker("inspect","--format","{{.Id}}",edge) == old:
            docker("restart","--timeout","5",edge)
    inspect_services()
    require(registered() == required, "Unexpected Edge routes.")
    require(docker("inspect","--format","{{.Id}}",service("db")) == db_id,"DB changed during Edge sync.")
    print("Edge routes: " + ", ".join(sorted(required)) + ". Database container unchanged.")


def check():
    status = inspect_services()
    private_listeners()
    client = {"url":API,"publishableKey":status["PUBLISHABLE_KEY"],"anonKey":status["ANON_KEY"]}
    endpoints = ((57521,"/auth/v1/health"),(57521,"/rest/v1/"),(57521,"/storage/v1/status"),
                 (57524,"/api/v1/messages?limit=1"))
    for port,path in endpoints:
        conn = http.client.HTTPConnection("127.0.0.1",port,timeout=20)
        try:
            conn.request("GET",path,headers={"apikey":client["publishableKey"]} if port==57521 else {})
            result = conn.getresponse()
            require(result.status == 200,"Local endpoint not ready: " + path + " HTTP " + str(result.status))
            result.read()
        finally:
            conn.close()
    tmp = STATE / "client.new"
    tmp.write_text(json.dumps(client),encoding="utf-8")
    tmp.replace(STATE / "client.json")
    print(f"Verified local API {API}, Mailpit {MAIL}, PostgreSQL 127.0.0.1:57522.")
    print("Client settings are in the private client.json.")


def up():
    local_settings()
    existing = docker("ps","-aq","--filter","label=" + CLI_LABEL + "=" + PROJECT)
    if existing:
        inspect_networks()
        bound = docker("inspect","--format",'{{index .Config.Labels "com.supabase.cli.workdir"}}',service("db"))
        require(Path(bound).resolve() == WORK.resolve(), "Unexpected database owner.")
        setup_gate()
        check()
        return
    deploy_files()
    config()
    setup_networks()
    setup_gate()
    try:
        private_listeners()
        print("Starting the local Supabase services. No product migrations or seed.")
        cli("start","--network-id",NET,"-x",EXCLUDE,timeout=1200)
        check()
    except BaseException:
        # Do not destroy the database on a health failure. Close only our verified port map.
        if inspect_gate(running=False):
            docker("stop","--timeout","5",GATE)
        raise


def down():
    inspect_services()
    cli("stop","--project-id",PROJECT,timeout=300)
    docker("stop","--timeout","5",GATE)
    require(not docker("ps","-aq","--filter","label="+CLI_LABEL+"="+PROJECT), "Local services remain.")
    for kind in ("db","storage"):
        require(docker("volume","inspect","--format",'{{index .Labels "com.supabase.cli.project"}}',
                       service(kind)) == PROJECT, "Local volume not confirmed.")
    print("Local services stopped. Database and Storage volumes retained.")


def integration_test():
    status = inspect_services()
    private_listeners()
    credentials = {"url":API,"mail":MAIL,"publishable":status["PUBLISHABLE_KEY"],
                   "admin":status["SERVICE_ROLE_KEY"]}
    result = run(["node",str(HERE / "test.mjs")],cwd=ROOT,data=json.dumps(credentials).encode(),timeout=150)
    require(result.stdout, "Node or the official Supabase JS package is not ready.")
    checks = json.loads(result.stdout)
    for name in checks["passed"]:
        require(re.fullmatch("[a-z_]+",name), "Malformed status.")
        print("OK " + name)
    if result.returncode:
        step = checks.get("failure","")
        require(re.fullmatch("[a-z_]+",step),"Malformed test result.")
        raise LocalError("Failed local check: " + step)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command",choices=("up","status","down","sync","test"))
    args = parser.parse_args()
    if args.command == "up":
        create_state()
    preflight()
    with operation():
        {"up":up,"status":check,"down":down,"sync":sync,"test":integration_test}[args.command]()


if __name__ == "__main__":
    safe_main(main)
