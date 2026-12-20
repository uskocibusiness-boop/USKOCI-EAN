"""Prepare a standalone web bundle. No configuration, network or deployment."""
import argparse
from pathlib import Path
import shutil

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def bundle(destination):
    directory = destination.expanduser().resolve()
    if directory.is_relative_to(ROOT) or not directory.parent.is_dir() or directory.exists():
        raise SystemExit("Choose a new directory outside the source tree with an existing parent.")
    files = [HERE / asset for asset in ("page.html","portal.mjs","labels.mjs","portal.css")]
    files.extend(ROOT/"assets"/"brand"/name for name in ("logo.png","symbol.png"))
    worker = HERE/"worker.mjs"
    if any(not path.is_file() or path.is_symlink() for path in [worker,*files]):
        raise SystemExit("Missing or invalid source file.")
    directory.mkdir()
    public = directory/"public"/"prava"
    public.mkdir(parents=True)
    shutil.copyfile(worker,directory/worker.name)
    for source in files:
        shutil.copyfile(source,public/source.name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination",type=Path)
    bundle(parser.parse_args().destination)
    print("Prepared portal assets only.")
