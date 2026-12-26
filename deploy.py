"""Deploy EqManager to WoW Forever on Linux, optionally packaging the same files."""

import argparse
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parent
ADDONS = (Path.home() / ".steam/steam/steamapps/compatdata/3857424383/pfx/drive_c"
          / "Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns")
NAME = "EqManager"


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT).decode()


def source_files():
    # Git applies exclusions to untracked files only, so filter tracked files too.
    def paths(*args):
        return set(git("ls-files", "-z", "--exclude-from=.curseignore", *args).split("\0")) - {""}

    files = paths("--cached", "--others", "--exclude-standard")
    files -= paths("--cached", "--ignored", "--exclude-from=.gitignore")
    files.discard(".gitignore")
    for name in files:
        path = ROOT / name
        if path.resolve() != path or not path.is_file():
            raise ValueError(f"Missing or unsafe source file: {name}")

    toc = NAME + ".toc"
    if toc not in files:
        raise ValueError(f"Missing {toc}")
    for line in (ROOT / toc).read_text(encoding="utf-8-sig").splitlines():
        entry = line.strip().replace("\\", "/")
        if entry and not entry.startswith("#") and entry not in files:
            raise ValueError(f"Missing TOC entry: {entry}")
    return sorted(files)


def deploy(dry_run, package):
    target = ADDONS / NAME
    if not ADDONS.is_dir():
        raise ValueError(f"WoW Forever AddOns directory missing: {ADDONS}")
    if target.is_symlink() or ROOT.is_relative_to(target.resolve()) or target.resolve().is_relative_to(ROOT):
        raise ValueError(f"Unsafe deployment path: {target}")
    if target.exists():
        if not target.is_dir() or any(p.is_symlink() for p in target.rglob("*")):
            raise ValueError(f"Expected a normal addon directory without links: {target}")
        if any(target.iterdir()) and not (target / (NAME + ".toc")).is_file():
            raise ValueError(f"Unrecognized addon directory: {target}")

    files = source_files()
    print(f"Deploying {len(files)} files to {target}")
    if package:
        revision = git("rev-parse", "--short", "HEAD").strip()
        archive = ADDONS / f"{NAME}-{revision}.zip"
        print(f"Packaging {archive}")
    if dry_run:
        print("Dry run successful. No files changed.")
        return

    # Stage on the same filesystem. Keep the old installation until verification succeeds.
    with tempfile.TemporaryDirectory(dir=ADDONS, prefix=".eqmanager-") as tmp:
        stage = Path(tmp) / NAME
        backup = Path(tmp) / "previous"
        for name in files:
            output = stage / name
            output.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, output)
            if output.read_bytes() != (ROOT / name).read_bytes():
                raise OSError(f"Copy verification failed: {name}")
        if package:
            zip_path = Path(tmp) / archive.name
            with ZipFile(zip_path, "w", ZIP_DEFLATED) as bundle:
                for name in files:
                    bundle.write(stage / name, f"{NAME}/{name}")
            with ZipFile(zip_path) as bundle:
                if bundle.testzip() is not None:
                    raise OSError("ZIP verification failed")
            zip_path.replace(archive)

        if target.exists():
            target.rename(backup)
        try:
            stage.rename(target)
        except OSError:
            if backup.exists():
                backup.rename(target)
            raise

    if package:
        for old in ADDONS.glob(f"{NAME}-*.zip"):
            if old != archive and re.fullmatch(r"EqManager-[0-9a-f]{7,40}\.zip", old.name):
                old.unlink()
    print("Verified EqManager deployment.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dry-run", action="store_true", help="Validate without writing files")
    parser.add_argument("--package", action="store_true", help="Also build a commit-stamped ZIP")
    args = parser.parse_args()
    try:
        deploy(args.dry_run, args.package)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"EqManager deployment failed: {error}\n")
