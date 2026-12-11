"""Extract the already-tracked Serbian district polygons for an empty hosted LAB."""

from __future__ import annotations

import hashlib
from pathlib import Path

from pglast import parse_sql


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "supabase/migrations/20261122084958_worker_regions_districts_unlimited_areas.sql"
OUT = ROOT.parent / "USKOCI-DEV-REFERENCE-20261211/generated/hosted_lab_district_seed.sql"
START = "INSERT INTO private.rs_district_boundary (code, name, geom) VALUES"
SOURCE_SHA256 = "5360ae2709ae98dfcee442bef9050d11ea9990114b8533881d22094528e807bb"
DEV_EWKB_FINGERPRINT = "c1f800218e17cfa100e6ecea6ec62fa1"


def main() -> None:
    source = SOURCE.read_text(encoding="utf-8")
    start = source.index(START)
    end = source.index(";", start) + 1
    seed = source[start:end]
    assert seed.count("('RS-") == 25
    assert len(parse_sql(seed)) == 1
    source_hash = hashlib.sha256(SOURCE.read_bytes()).hexdigest()
    assert source_hash == SOURCE_SHA256, "district source changed; inspect before replay"
    sql = (
        "-- LAB only; public district boundaries, no business rows.\n"
        "DO $guard$ BEGIN\n"
        "  IF NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker "
        "WHERE project_ref='fvyqqudqvizjrxaflhex')\n"
        "     OR (SELECT count(*) FROM private.rs_district_boundary)<>0\n"
        "  THEN RAISE EXCEPTION 'LAB_DISTRICT_SEED_PREFLIGHT'; END IF;\n"
        "END $guard$;\n"
        + seed
        + "\nDO $post$ BEGIN\n"
        "  IF (SELECT count(*) FROM private.rs_district_boundary)<>25\n"
        "     OR EXISTS (SELECT 1 FROM private.rs_district_boundary "
        "WHERE NOT extensions.st_isvalid(geom))\n"
        "     OR (SELECT md5(string_agg(code||encode(extensions.st_asewkb(geom),'hex'),'' "
        "ORDER BY code)) FROM private.rs_district_boundary)<>\n"
        f"        '{DEV_EWKB_FINGERPRINT}'\n"
        "  THEN RAISE EXCEPTION 'LAB_DISTRICT_SEED_POSTFLIGHT'; END IF;\n"
        "END $post$;\n"
    )
    assert len(parse_sql(sql)) == 3
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(sql, encoding="utf-8")
    print(f"source_sha256={source_hash}")
    print(f"sql_sha256={hashlib.sha256(sql.encode()).hexdigest()}")
    print(f"sql_bytes={len(sql.encode())}")
    print(f"output={OUT}")


if __name__ == "__main__":
    main()
