"""Security unit tests for Firebase Admin ADC config & non-leaking secret scanner."""

from __future__ import annotations

import os
from pathlib import Path
from unittest import mock

import pytest

from backend.core.exceptions import ConfigurationError
from backend.firebase import firebase_config
from scripts import secret_scan


def test_firebase_config_requires_credentials_when_unset(monkeypatch: pytest.MonkeyPatch) -> None:
    firebase_config.reset_firebase_state()
    monkeypatch.setenv("FIREBASE_CREDENTIALS_PATH", "")
    monkeypatch.delenv("GOOGLE_APPLICATION_CREDENTIALS", raising=False)
    monkeypatch.delenv("FIREBASE_USE_ADC", raising=False)
    monkeypatch.delenv("USE_APPLICATION_DEFAULT_CREDENTIALS", raising=False)
    monkeypatch.delenv("K_SERVICE", raising=False)
    monkeypatch.delenv("FUNCTION_TARGET", raising=False)
    monkeypatch.setattr(firebase_config, "_load_dotenv_once", lambda: None)

    from backend.config.settings import get_settings
    get_settings.cache_clear()

    with pytest.raises(ConfigurationError):
        firebase_config._resolve_credentials_path()


def test_firebase_config_supports_adc_without_json_file(monkeypatch: pytest.MonkeyPatch) -> None:
    firebase_config.reset_firebase_state()
    monkeypatch.setenv("FIREBASE_CREDENTIALS_PATH", "")
    monkeypatch.delenv("GOOGLE_APPLICATION_CREDENTIALS", raising=False)
    monkeypatch.setenv("FIREBASE_USE_ADC", "true")
    monkeypatch.setattr(firebase_config, "_load_dotenv_once", lambda: None)

    from backend.config.settings import get_settings
    get_settings.cache_clear()

    resolved = firebase_config._resolve_credentials_path()
    assert resolved is None


def test_secret_scanner_detects_synthetic_patterns_without_printing_values() -> None:
    synthetic = 'type_key = "type": "service_account"\n' 'GEMINI_API_KEY=AIzaSySyntheticTestValue1234567890'
    findings = secret_scan.scan_text(
        synthetic,
        location_prefix="tmp/example.txt",
        scope="worktree",
    )
    rule_ids = {f.rule_id for f in findings}
    assert "SERVICE_ACCOUNT_JSON_TYPE" in rule_ids
    assert "GEMINI_OR_GOOGLE_KEY_ASSIGNMENT" in rule_ids
    for f in findings:
        assert "AIzaSySyntheticTestValue" not in f.detail
        assert "AIzaSySyntheticTestValue" not in f.location


def test_no_adminsdk_json_inside_android_or_build_bundles() -> None:
    repo_root = Path(__file__).resolve().parents[2]
    bundle_findings = secret_scan.scan_build_bundles(repo_root)
    assert bundle_findings == []

    for sub in ("android", "apps/mobile", "apps/web", "apps/desktop", "packages"):
        base = repo_root / sub
        if not base.exists():
            continue
        adminsdk_files = list(base.rglob("*firebase-adminsdk*.json"))
        assert adminsdk_files == [], f"Unexpected adminsdk key found inside {sub}"


def test_secret_scanner_allows_env_example_templates() -> None:
    for rel in (
        ".env.example",
        "backend/.env.example",
        "backend/firebase/functions/.env.example",
        "apps/mobile/android/key.properties.example",
    ):
        assert secret_scan._matches_sensitive_filename(rel) is None
