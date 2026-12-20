"""Shared local-only checks. This module never forwards project environment files."""
from __future__ import annotations

import json
import os
from contextlib import contextmanager
from pathlib import Path
import re
import subprocess
import urllib.parse

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
_EXISTING = ROOT.parent / "studio" / "privremeno"
_ACTIVE = (_EXISTING / "server-novi/run.json").is_file()
_LOCAL = _EXISTING if _ACTIVE else Path(os.environ.get("LOCALAPPDATA","")) / "Uskoci"
STATE = Path(os.environ.get("USKOCI_LOCAL_HOME", str(_LOCAL / "server-novi")))
WORK = STATE / "project"
CLI = Path(os.environ.get("USKOCI_SUPABASE_CLI", str(_LOCAL / "alati/node_modules/.bin/supabase.cmd")))
PROJECT = "uskociproizvod"
LABEL = "rs.uskoci.local"
CLI_LABEL = "com.supabase.cli.project"
NET = PROJECT + "-isolated"
BRIDGE = PROJECT + "-loopback"
GATE = PROJECT + "-ports"
PROXY = "haproxy@sha256:b0277d2d1dd31051fc74fe5f81b3ed1c9df10046b43a5ec3cf7eb3ce1e7a7d62"
PORTS = (57521, 57522, 57524)
API, MAIL = "http://127.0.0.1:57521", "http://127.0.0.1:57524"
SERVICES = ("db", "auth", "kong", "rest", "storage", "realtime", "edge_runtime", "inbucket")
BASE = {k: v for k, v in os.environ.items() if k.upper() in {
    "SYSTEMDRIVE", "SYSTEMROOT", "WINDIR", "COMSPEC", "USERPROFILE", "APPDATA",
    "LOCALAPPDATA", "PROGRAMFILES", "PATHEXT", "PATH", "TEMP", "TMP", "HOMEDRIVE",
    "HOMEPATH", "PROGRAMDATA",
}}
BASE.update(SUPABASE_HOME=str(STATE / "cli-home"), DOCKER_CONTEXT="desktop-linux",
            SUPABASE_TELEMETRY_DISABLED="true", DO_NOT_TRACK="1")


class LocalError(Exception):
    pass


def require(condition, message):
    if not condition:
        raise LocalError(message)


def run(argv, *, cwd=STATE, env=BASE, timeout=120, data=None):
    return subprocess.run(argv, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          input=data, timeout=timeout)


def docker(*args, timeout=120):
    result = run(["docker", "--context", "desktop-linux", *args], timeout=timeout)
    require(result.returncode == 0, "Docker failed during " + args[0])
    return result.stdout.decode("utf-8").strip()


def no_link(path):
    require(not path.is_symlink() and not getattr(path, "is_junction", lambda: False)()
            and not (path.exists() and getattr(path.lstat(),"st_file_attributes",0) & 0x400),
            "Unexpected linked path in local setup.")


def check_paths():
    require(os.name == "nt" and CLI.is_file(), "Windows, Docker Desktop and the pinned Supabase CLI are required.")
    for path in (STATE,CLI):
        require(path.is_absolute() and len(path.parts)>=3 and ".." not in path.parts
                and re.fullmatch(r"[A-Za-z]:",path.drive) and not re.search(r"[&|;<>%!\"\r\n]",str(path))
                and not path.resolve().is_relative_to(ROOT), "Expected a local path outside this repository.")
        for parent in path.parents:
            no_link(parent)
    require(not ROOT.is_relative_to(STATE.resolve()) and not CLI.resolve().is_relative_to(STATE.resolve())
            and CLI.name.lower() in ("supabase.exe","supabase.cmd"), "Use a separate local state directory and CLI.")
    for path in (STATE, WORK, WORK / "supabase", STATE / "run.json",STATE / "client.json",
                 WORK / "supabase/signing_keys.json", WORK / "supabase/functions"):
        no_link(path)


def preflight():
    check_paths()
    require(docker("context", "inspect", "desktop-linux", "--format",
                   '{{(index .Endpoints "docker").Host}}') == "npipe:////./pipe/dockerDesktopLinuxEngine",
            "Only the local Docker Desktop daemon is accepted.")
    result = run([str(CLI), "--version"])
    require(result.returncode == 0 and result.stdout.strip() == b"3.7.0", "Supabase CLI 3.7.0 required.")


def cli(*args, work=WORK, timeout=180):
    require(work.resolve().is_relative_to(STATE.resolve()), "CLI workdir must remain private.")
    for rel in (".env", "supabase/.env", "supabase/.temp/project-ref"):
        require(not (work / rel).exists(), "Refusing linked or externally configured workspace.")
    config = work / "supabase/config.toml"
    require(config.is_file() and config.read_text("utf-8").split("project_id = ", 1)[1].splitlines()[0]
            == f'"{PROJECT}"', "Unexpected project.")
    params = json.loads((STATE / "run.json").read_bytes())
    require(set(params) == {"SUPABASE_AUTH_JWT_SECRET", "SUPABASE_DB_PASSWORD"}, "Invalid local settings.")
    # All subcommands are selected inside the scripts. No caller-supplied CLI flags.
    require(not any(arg.startswith("--remote") or arg in ("--all","--no-backup","reset","link") for arg in args),
            "Remote and reset operations are disabled.")
    command = [str(CLI), *args, "--workdir", str(work), "--agent=no"]
    result = run(command, cwd=work, env=BASE | params, timeout=timeout)
    if result.returncode:
        code = re.search(rb"SQLSTATE[ :]+([A-Z0-9]{5})",result.stderr)
        reason = " SQLSTATE " + code[1].decode("ascii") if code else ""
        raise LocalError("Supabase CLI failed during " + args[0] + reason)
    return result.stdout


def service(which):
    require(which in SERVICES, "Unknown local service.")
    return f"supabase_{which}_{PROJECT}"


def inspect_networks():
    formats = '{{.Name}} {{.Internal}} {{index .Labels "rs.uskoci.local"}} {{index .Options "com.docker.network.bridge.host_binding_ipv4"}}'
    values = docker("network","inspect","--format",formats,NET,BRIDGE)
    require(values.splitlines() == [f"{NET} true {PROJECT} 127.0.0.1", f"{BRIDGE} false {PROJECT} 127.0.0.1"],
            "Network ownership or binding does not match.")


def inspect_gate(*, running=True):
    fmt = ('{{.Config.Image}} {{index .Config.Labels "rs.uskoci.local"}} {{.State.Running}} '
           '{{range $n,$v := .NetworkSettings.Networks}}{{$n}},{{end}} {{json .HostConfig.PortBindings}}')
    raw = docker("inspect", "--format", fmt, GATE)
    image, owner, active, nets, bindings = raw.split(" ",4)
    require(image == PROXY and owner == PROJECT and (not running or active == "true")
            and set(nets.rstrip(",").split(",")) == {NET,BRIDGE}, "Wrong gateway.")
    require(json.loads(bindings) == {f"{p}/tcp":[{"HostIp":"127.0.0.1","HostPort":str(p)}] for p in PORTS},
            "Unexpected port binding.")
    return active == "true"


def inspect_services():
    inspect_networks()
    inspect_gate()
    bound = docker("inspect","--format",'{{index .Config.Labels "com.supabase.cli.workdir"}}',service("db"))
    require(Path(bound).resolve() == WORK.resolve(),"Database belongs to a different local state directory.")
    fmt = ('{{.Name}} {{index .Config.Labels "com.supabase.cli.project"}} {{.HostConfig.NetworkMode}} '
           '{{len .NetworkSettings.Networks}} {{.State.Running}} {{json .NetworkSettings.Ports}}')
    names = [service(k) for k in SERVICES]
    lines = docker("inspect","--format",fmt,*names).splitlines()
    require(len(lines) == len(names),"Incomplete service set.")
    for name,line in zip(names,lines,strict=True):
        actual, owner, network, count, running, ports = line.split(" ",5)
        require([actual,owner,network,count,running] == ["/"+name,PROJECT,NET,"1","true"]
                and not any((json.loads(ports) or {}).values()), "Unsafe or missing service " + name)
    status = json.loads(cli("status","-o","json"))
    db = urllib.parse.urlsplit(status["DB_URL"])
    require((status["API_URL"],status["MAILPIT_URL"],db.hostname,db.port,db.path)
            == (API,MAIL,"127.0.0.1",57522,"/postgres"), "Unexpected endpoint.")
    require(status["JWT_SECRET"] == json.loads((STATE / "run.json").read_bytes())["SUPABASE_AUTH_JWT_SECRET"],
            "Signing configuration has changed.")
    return status


@contextmanager
def operation():
    import msvcrt
    with (STATE / "operation.lock").open("a+b") as lock:
        lock.seek(0)
        try:
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError:
            raise LocalError("Another local operation is active.") from None
        try:
            yield
        finally:
            lock.seek(0)
            msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)


def safe_main(main):
    try:
        main()
    except LocalError as err:
        raise SystemExit(str(err)) from None
    except Exception as err:
        # Never echo tokens, captured process output, request bodies or local service environment.
        raise SystemExit("Local operation failed (" + type(err).__name__ + ").") from None
