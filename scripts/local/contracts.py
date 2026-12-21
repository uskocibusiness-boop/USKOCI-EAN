"""Run server-only contracts on the isolated local product, never a URL."""
from pathlib import Path
from runtime import inspect_services, operation, preflight, require, run, safe_main, service


def main():
    preflight()
    with operation():
        inspect_services()
        directory = Path(__file__).resolve().parents[2] / "tests" / "database"
        fixture = (directory / "00_fixture.sql").read_text(encoding="utf-8")
        # Numeric prefixes continue past 99. Never run the fixture as a case.
        cases = sorted(
            (case for case in directory.glob("[1-9][0-9]*_*.sql")
             if case.name.partition("_")[0].isdigit()),
            key=lambda case: (int(case.name.partition("_")[0]), case.name),
        )
        require(cases, "No server contracts installed.")
        for case in cases:
            sql = "\n".join(["begin;", "set local statement_timeout='45s';", fixture,
                             case.read_text(encoding="utf-8"), "rollback;"])
            result = run(["docker", "--context", "desktop-linux", "exec", "-i", service("db"),
                          "psql", "-X", "-w", "-qAt", "-v", "ON_ERROR_STOP=1", "-h", "127.0.0.1",
                          "-U", "postgres", "-d", "postgres"], data=sql.encode("utf-8"))
            if result.returncode:
                # Do not print arbitrary query parameters or data from a table.
                messages = result.stderr.decode("utf-8", errors="replace").splitlines()
                summary = next((s for s in messages if s.startswith("ERROR:")), "check SQL in isolation")
                require(False, case.name + " " + summary[:150])
            print(case.name, "ok")


if __name__ == "__main__":
    safe_main(main)
