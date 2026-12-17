"""Offline update tests. Only temporary repositories, no app installation."""

import shutil
import subprocess
import sys
from pathlib import Path
from runpy import run_path

import pytest

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "scripts"
CHECKS = run_path(SCRIPTS / "check_custom_provider.py")["CHECKS"]

pytestmark = pytest.mark.skipif(not (ROOT / "app").is_dir(), reason="needs macOS sources")


def run(directory, *args, check=True):
    return subprocess.run(args, cwd=directory, capture_output=True, text=True, check=check)


def git(directory, *args):
    return run(directory, "git", *args).stdout.strip()


@pytest.fixture
def project(tmp_path):
    scripts = tmp_path / "scripts"
    scripts.mkdir()
    for name in ("check_zh.py", "check_custom_provider.py", "update-zh.sh"):
        shutil.copy2(SCRIPTS / name, scripts)
    shutil.copytree(ROOT / "app/Localization", tmp_path / "app/Localization")
    (tmp_path / "app/Sources/FreefallApp").mkdir(parents=True)
    (tmp_path / "app/Sources/FreefallApp/View.swift").write_text('Text(ffText("Settings"))\n')
    for relative in CHECKS:
        source = ROOT / relative
        destination = tmp_path / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, destination)
    return tmp_path


def test_check_zh_reports_untranslated_labels_and_rejects_corrupt_tables(project):
    def audit():
        return run(project, sys.executable, "scripts/check_zh.py", check=False)

    assert audit().returncode == 0
    path = project / "app/Sources/FreefallApp/View.swift"
    path.write_text('Text(ffText("New label"))\nButton("New button") {}\n')
    result = audit()
    assert result.returncode == 0
    assert "New label" in result.stderr and "New button" in result.stderr
    table = project / "app/Localization/zh-Hans.lproj/Interface.strings"
    original = table.read_text()
    for broken in (
        original.replace("{0}", "{99}", 1),
        original.replace("%.1f", "%d", 1),
        original + '"Settings" = "设置";\n',
        original.replace('"Settings" = "设置";', ""),
        original.replace('"Settings" = "设置";', '"Settings" = "";'),
    ):
        table.write_text(broken)
        assert audit().returncode != 0


@pytest.mark.skipif(sys.platform != "darwin", reason="macOS shell script uses plutil")
def test_merge_only_protects_local_edits_and_stops_before_conflict(project):
    upstream = project / "upstream"
    local = project / "local"
    upstream.mkdir()

    def identity(path):
        git(path, "config", "user.name", "Freefall test")
        git(path, "config", "user.email", "test@example.com")
        git(path, "config", "commit.gpgsign", "false")

    def commit(path, message):
        git(path, "add", ".")
        git(path, "commit", "-qm", message)

    def update():
        return run(local, "./scripts/update-zh.sh", "--merge-only", check=False)

    git(upstream, "init", "-q", "-b", "main")
    identity(upstream)
    (upstream / "line").write_text("original\n")
    commit(upstream, "base")
    git(project, "clone", "-q", str(upstream), str(local))
    identity(local)
    git(local, "remote", "add", "upstream", str(upstream))
    shutil.copytree(project / "scripts", local / "scripts")
    shutil.copytree(project / "app", local / "app")
    shutil.copytree(project / "src", local / "src")
    shutil.copytree(project / "tests", local / "tests")
    (local / "line").write_text("中文\n")
    commit(local, "translations")
    assert "分支" in update().stderr
    git(local, "switch", "-c", "codex/zh-CN")
    (upstream / "new").write_text("new feature")
    commit(upstream, "feature")
    (local / "dirty").write_text("unsaved")
    assert "未提交" in update().stderr
    assert (local / "dirty").read_text() == "unsaved" and not (local / "new").exists()
    (local / "dirty").unlink()
    result = update()
    assert result.returncode == 0, result.stderr
    assert (local / "new").read_text() == "new feature"
    assert (local / "line").read_text() == "中文\n"
    head = git(local, "rev-parse", "HEAD")
    assert update().returncode == 0 and git(local, "rev-parse", "HEAD") == head
    (upstream / "line").write_text("upstream rewrite\n")
    commit(upstream, "conflicting change")
    result = update()
    assert result.returncode != 0 and "无法自动合并" in result.stderr
    assert git(local, "rev-parse", "HEAD") == head
    assert not git(local, "status", "--porcelain")
    assert (local / "line").read_text() == "中文\n"
