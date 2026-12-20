"""Opt-in test markets only inside the isolated local stack."""
import argparse
from runtime import docker, inspect_services, operation, preflight, require, safe_main, service


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--markets", nargs="+", default=["RS"],
                        choices=("RS", "BA", "HR", "SI", "ME", "MK", "AL"))
    args = parser.parse_args()
    preflight()
    with operation():
        inspect_services()
        codes = ",".join("'" + code + "'" for code in sorted(set(args.markets)))
        query = ("UPDATE private.markets SET state='TRIAL',terms_version='trial.1',"
                 "privacy_version='trial.1',business_enabled=true "
                 f"WHERE id IN ({codes}) AND state IN ('CLOSED','TRIAL') RETURNING id")
        rows = docker("exec", service("db"), "psql", "-X", "-w", "-qAt", "-v", "ON_ERROR_STOP=1",
                      "-h", "127.0.0.1", "-U", "postgres", "-d", "postgres", "-c", query)
        require(set(rows.splitlines()) == set(args.markets), "Unexpected local market status.")
        print("Trial enabled locally for " + ", ".join(sorted(set(args.markets))))


if __name__ == "__main__":
    safe_main(main)
