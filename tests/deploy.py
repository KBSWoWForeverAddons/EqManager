"""Exercise the Linux post-commit hook with a temporary repo and Steam home."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from zipfile import ZipFile

source = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    repo = Path(tmp) / "test repo"
    repo.mkdir()
    env = dict(os.environ, HOME=tmp)
    for key in list(env):
        if key.startswith("GIT_"):
            del env[key]

    def run(*args, success=True):
        result = subprocess.run(args, cwd=repo, env=env, capture_output=True, text=True)
        assert (result.returncode == 0) == success, result.stderr
        return result.stdout.strip()

    for name in ("deploy.py", ".githooks/post-commit", ".gitignore", ".curseignore"):
        (repo / name).parent.mkdir(exist_ok=True)
        shutil.copy(source / name, repo / name)
    (repo / "EqManager.toc").write_text("ui\\main.lua\n")
    (repo / "ui").mkdir()
    (repo / "ui/main.lua").write_text("-- test")
    (repo / "README.md").touch()
    (repo / "AGENTS.md").touch()
    (repo / "wow_paths.json").touch()
    run("git", "init", "-q")
    run("git", "config", "core.hooksPath", ".githooks")
    run("git", "add", ".")
    addons = Path(run("python3", "-B", "-c", "import deploy; print(deploy.ADDONS)"))
    assert addons.is_relative_to(tmp)
    run("python3", "deploy.py", success=False)
    addons.mkdir(parents=True)
    run("python3", "deploy.py", "--dry-run")
    assert not list(addons.iterdir())

    target = addons / "EqManager"
    for i in range(2):
        run("git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
            "commit", "--allow-empty", "-m", "test")
        revision = run("git", "rev-parse", "--short", "HEAD")
        archive = addons / f"EqManager-{revision}.zip"
        assert list(addons.glob("*.zip")) == [archive]
        assert not (target / "stale.lua").exists()
        with ZipFile(archive) as bundle:
            assert set(bundle.namelist()) == {
                "EqManager/EqManager.toc", "EqManager/ui/main.lua", "EqManager/README.md"}
            for name in bundle.namelist():
                assert bundle.read(name) == (addons / name).read_bytes()
        (target / "stale.lua").touch()

    (target / "link").symlink_to(repo)
    run("python3", "deploy.py", success=False)
    (target / "link").unlink()
    (repo / "EqManager.toc").write_text("missing.lua\n")
    run("python3", "deploy.py", success=False)
    assert (target / "ui/main.lua").read_text() == "-- test"
    print("Linux deployment and post-commit tests passed.")
