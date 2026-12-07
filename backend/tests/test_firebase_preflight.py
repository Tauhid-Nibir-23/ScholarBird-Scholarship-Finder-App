import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))

import firebase_preflight  # noqa: E402


def test_preflight_passes_for_explicit_staging_project_dry_run():
    ok, lines, resolved = firebase_preflight.run_preflight(
        target_env="staging",
        project_arg="scholarbird-staging-demo",
        skip_subprocess=True,
    )
    assert ok is True, lines
    assert resolved == "scholarbird-staging-demo"
    assert any("Firestore indexes: 30 composite indexes, 1 fieldOverrides" in ln for ln in lines)


def test_preflight_blocks_staging_targeting_production_project():
    ok, lines, resolved = firebase_preflight.run_preflight(
        target_env="staging",
        project_arg="scholarbird-6b7f3",
        skip_subprocess=True,
    )
    assert ok is False
    assert resolved == "scholarbird-6b7f3"
    assert any("SAFETY BLOCK" in ln for ln in lines)


def test_preflight_blocks_unconfigured_staging_alias():
    ok, lines, _ = firebase_preflight.run_preflight(
        target_env="staging",
        project_arg=None,
        skip_subprocess=True,
    )
    assert ok is False
    assert any("No Firebase project resolved" in ln for ln in lines)


def test_cli_deploy_requires_matching_confirm_project():
    proc = subprocess.run(
        [
            sys.executable,
            str(ROOT / "scripts/firebase_preflight.py"),
            "--env",
            "staging",
            "--project",
            "scholarbird-staging-demo",
            "--deploy",
            "--confirm-project",
            "wrong-project",
        ],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
    )
    assert proc.returncode == 2
    assert "SAFETY BLOCK" in proc.stderr
