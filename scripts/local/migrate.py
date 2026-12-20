"""Plan by default. Only --apply calls the local Supabase migration engine."""
import argparse
import hashlib
import json
import re
import tempfile
from pathlib import Path

from runtime import ROOT, PROJECT, STATE, cli, docker, inspect_services, no_link, operation, preflight, require, safe_main, service


def read_versions():
    def select(sql):
        return docker("exec", service("db"), "psql", "-X", "-w", "-qAt", "-v", "ON_ERROR_STOP=1",
                      "-h","127.0.0.1","-U","postgres","-d","postgres",
                      "-c", "BEGIN READ ONLY; " + sql + "; ROLLBACK;")
    if select("SELECT to_regclass('supabase_migrations.schema_migrations') IS NOT NULL") == "f":
        return []
    return select("SELECT version FROM supabase_migrations.schema_migrations ORDER BY version").splitlines()


def migrate(apply, through=None):
    inspect_services()
    source = ROOT / "supabase" / "migrations"
    no_link(source.parent)
    no_link(source)
    require(source.is_dir(), "No migrations directory.")
    files = {}
    for item in sorted(source.glob("*.sql")):
        no_link(item)
        match = re.fullmatch(r"([0-9]{14})_([A-Za-z0-9_-]+)\.sql", item.name)
        require(match and match[1] not in files and item.is_file(), "Migration name or version is invalid.")
        if through is None or match[1] <= through:
            files[match[1]] = (item.name, item.read_bytes())
    require(through is None or through in files, "Choose an existing 14-digit migration version with --through.")
    require(all(sql.strip() for _,sql in files.values()), "Empty migration. Finish it or choose an earlier --through.")
    history = STATE / "checksums.json"
    saved = json.loads(history.read_bytes()) if history.exists() else {}
    digests = {v:hashlib.sha256(sql).hexdigest() for v, (_,sql) in files.items()}
    db = read_versions()
    require(db == list(files)[:len(db)], "Database history is not a prefix of the local migrations.")
    require(all(v in db and digests.get(v) == h for v,h in saved.items()), "Applied SQL has changed.")
    if db:
        require(set(db) == set(saved), "History without locally verified hashes. Review before applying.")
    pending = [v for v in files if v not in db]
    print(f"Existing: {len(db)}. Pending: {len(pending)}.")
    for version in pending:
        print(files[version][0])
    if not pending:
        return
    # The permanent project never contains migrations. Startup cannot apply product SQL.
    with tempfile.TemporaryDirectory(prefix="migration-",dir=STATE) as folder:
        work = Path(folder)
        target = work / "supabase/migrations"
        target.mkdir(parents=True)
        (work / "supabase/config.toml").write_text(
            f'project_id = "{PROJECT}"\n[api]\nport = 57521\n[db]\nport = 57522\nshadow_port = 57520\nmajor_version = 17\n'
            '[db.seed]\nenabled = false\n', encoding="utf-8")
        for name,sql in files.values():
            (target / name).write_bytes(sql)
        cli("migration","list",work=work)
        if not apply:
            print("Read-only plan. Use --apply to run the files above.")
            return
        try:
            cli("migration","up",work=work,timeout=900)
        finally:
            # Earlier migrations may have committed even when a later one fails.
            after = read_versions()
            require(after == list(files)[:len(after)] and after[:len(db)] == db, "Unexpected migration history.")
            tmp = STATE / "checksums.pending"
            tmp.write_text(json.dumps({v:digests[v] for v in after},indent=2)+"\n",encoding="utf-8")
            tmp.replace(history)
        require(after == list(files), "Pending migrations remain.")
        print(f"Verified {len(after)} local migration versions.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--through", metavar="VERSION", help="Stop at this exact local migration version (inclusive).")
    args = parser.parse_args()
    preflight()
    with operation():
        migrate(args.apply, args.through)


if __name__ == "__main__":
    safe_main(main)
