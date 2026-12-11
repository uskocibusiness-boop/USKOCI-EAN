"""Reassemble the chunked, read-only R01 catalog capture outside Git.

The result is suitable as an input candidate for scripts/bootstrap/generate.py.
It contains routine source but no application/Auth rows or Vault secrets.
"""

import argparse
import json
from pathlib import Path


def chunks(directory: Path, stem: str) -> list:
    files = sorted(directory.glob(f"{stem}_*.json"))
    expected = [f"{stem}_{index:02d}.json" for index in range(len(files))]
    if not files or [path.name for path in files] != expected:
        raise ValueError(f"Missing or noncontiguous {stem} chunks")
    return [row for path in files for row in json.loads(path.read_text(encoding="utf-8"))]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("snapshot_dir", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    source = args.snapshot_dir.resolve()
    data = json.loads((source / "manifest.json").read_text(encoding="utf-8"))
    data["catalog_sections"] = {
        path.name.removeprefix("catalog_").removesuffix(".json"):
        json.loads(path.read_text(encoding="utf-8"))
        for path in sorted(source.glob("catalog_*.json"))
    }
    data["function_definitions"] = chunks(source, "functions")
    data["function_inventory"] = chunks(source, "function_inventory")
    if len(data["function_inventory"]) != len(data["function_definitions"]):
        raise ValueError("Function inventory/definition count mismatch")
    if data["catalog_sections"].get("function_inventory") != data["function_inventory"]:
        raise ValueError("Catalog/function inventory mismatch")
    args.output.resolve().write_text(
        json.dumps({"data": data}, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    print(f"functions={len(data['function_definitions'])} sections={len(data['catalog_sections'])}")


if __name__ == "__main__":
    main()
