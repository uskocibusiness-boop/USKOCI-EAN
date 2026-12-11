"""Verify a local, untracked LAB/DEV schema snapshot before destructive work."""

import argparse
import hashlib
import json
from pathlib import Path


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("snapshot_dir", type=Path)
    args = parser.parse_args()
    root = args.snapshot_dir.resolve()
    manifest = json.loads((root / "sha256_manifest.json").read_text(encoding="utf-8"))
    expected = manifest["files"]
    if not isinstance(expected, list) or not expected:
        raise ValueError("Empty snapshot manifest")
    names = [entry["name"] for entry in expected]
    if len(names) != len(set(names)):
        raise ValueError("Duplicate snapshot file name")
    present = {path.name for path in root.iterdir() if path.is_file()}
    if present != set(names) | {"sha256_manifest.json"}:
        raise ValueError("Snapshot file set differs from manifest")
    for entry in expected:
        path = root / entry["name"]
        data = path.read_bytes()
        if len(data) != entry["bytes"] or hashlib.sha256(data).hexdigest() != entry["sha256"]:
            raise ValueError(f"Snapshot checksum mismatch: {entry['name']}")
    print(f"verified={len(expected)} snapshot={root.name}")


if __name__ == "__main__":
    main()
