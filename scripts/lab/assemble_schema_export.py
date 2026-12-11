"""Assemble chunked, schema-only catalog exports into lab_load.py input.

The chunk directory is a local backup outside Git. No business/Auth rows are
read. The rowcount estimates are intentionally omitted from the assembled file.
"""

import argparse
import json
from pathlib import Path


def load_chunks(directory: Path, prefix: str) -> list[dict]:
    files = sorted(directory.glob(f"labx_{prefix}_*.json"))
    if not files:
        raise ValueError(f"No {prefix} chunks in {directory}")
    expected = [f"labx_{prefix}_{index:02d}.json" for index in range(len(files))]
    if [path.name for path in files] != expected:
        raise ValueError(f"Noncontiguous {prefix} chunks")
    rows: list[dict] = []
    for path in files:
        part = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(part, list):
            raise ValueError(f"Expected array in {path}")
        rows.extend(part)
    return rows


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("snapshot_dir", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    snapshot = args.snapshot_dir.resolve()
    output = args.output.resolve()
    manifest = json.loads((snapshot / "labx_manifest.json").read_text(encoding="utf-8"))
    if not isinstance(manifest, dict) or "schemas" not in manifest:
        raise ValueError("Invalid schema export manifest")
    manifest["functions"] = load_chunks(snapshot, "functions")
    manifest["tables"] = load_chunks(snapshot, "tables")
    output.write_text(json.dumps(manifest, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"tables={len(manifest['tables'])} functions={len(manifest['functions'])} output={output}")


if __name__ == "__main__":
    main()
