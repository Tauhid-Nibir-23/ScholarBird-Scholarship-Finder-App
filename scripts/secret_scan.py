#!/usr/bin/env python3
"""ScholarBird Non-Leaking Secret & Credential Hygiene Scanner.

Scans repository tracked/source files, optional built mobile/web artifacts,
and optionally all Git commits across ``--all`` refs for service-account JSONs,
private keys, committed `.env` files, keystores, and hardcoded API secrets.

Security invariant: NEVER prints matched secret values, tokens, or private keys.
Only rule IDs, file paths, commit hashes, and line numbers are reported.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Iterable, List, Optional, Sequence, Tuple

ROOT = Path(__file__).resolve().parent.parent

SENSITIVE_FILENAME_PATTERNS: Tuple[Tuple[str, re.Pattern[str]], ...] = (
    ("ADMIN_SDK_JSON", re.compile(r".*firebase-adminsdk.*\.json$", re.IGNORECASE)),
    ("SERVICE_ACCOUNT_JSON", re.compile(r"(^|/)service[-_]?account.*\.json$", re.IGNORECASE)),
    ("COMMITTED_DOTENV", re.compile(r"(^|/)\.env(\.[^/]+)?$", re.IGNORECASE)),
    ("KEYSTORE_FILE", re.compile(r".*\.(jks|keystore|p12|pfx)$", re.IGNORECASE)),
    ("KEY_PROPERTIES", re.compile(r"(^|/)key\.properties$", re.IGNORECASE)),
    ("PRIVATE_KEY_FILE", re.compile(r".*\.(pem|key)$", re.IGNORECASE)),
)

# Allow-listed template files that must not trigger COMMITTED_DOTENV.
ALLOWED_TEMPLATE_PATHS = {
    ".env.example",
    "backend/.env.example",
    "backend/firebase/functions/.env.example",
    "apps/mobile/android/key.properties.example",
}

CONTENT_SECRET_RULES: Tuple[Tuple[str, re.Pattern[str]], ...] = (
    (
        "PRIVATE_KEY_BLOCK",
        re.compile(r"-----BEGIN (?:RSA |EC |DSA |OPENSSH |PGP )?PRIVATE KEY-----"),
    ),
    (
        "SERVICE_ACCOUNT_JSON_TYPE",
        re.compile(r'"type"\s*:\s*"service_account"'),
    ),
    (
        "GEMINI_OR_GOOGLE_KEY_ASSIGNMENT",
        re.compile(
            r"(?:GEMINI_API_KEY|GOOGLE_API_KEY|API_KEY)\s*[:=]\s*['\"]?AIza[0-9A-Za-z_-]{20,}"
        ),
    ),
    (
        "SUPABASE_SERVICE_ROLE_ASSIGNMENT",
        re.compile(
            r"SUPABASE_SERVICE_ROLE_KEY\s*[:=]\s*['\"]?eyJ[A-Za-z0-9_-]{20,}"
        ),
    ),
    (
        "SSLCOMMERZ_SECRET_ASSIGNMENT",
        re.compile(
            r"SSLCOMMERZ_STORE_PASSWORD\s*[:=]\s*(?!defineSecret\(|process\.env\.)['\"]?[A-Za-z0-9!@#$%^&*_-]{6,}"
        ),
    ),
    (
        "AWS_ACCESS_KEY_ID",
        re.compile(r"\bAKIA[0-9A-Z]{16}\b"),
    ),
)

SKIP_SCAN_DIR_NAMES = {
    ".git",
    ".dart_tool",
    "build",
    "node_modules",
    "__pycache__",
    ".pytest_cache",
    "ephemeral",
    ".gradle",
    ".kotlin",
    ".puku",
}

TEXT_EXTENSIONS = {
    ".dart",
    ".py",
    ".js",
    ".ts",
    ".json",
    ".yaml",
    ".yml",
    ".xml",
    ".kts",
    ".gradle",
    ".properties",
    ".md",
    ".html",
    ".sh",
    ".ps1",
    ".sql",
    ".rules",
    ".rc",
    ".iss",
}


@dataclass(frozen=True)
class Finding:
    scope: str  # "worktree" | "bundle" | "git_history"
    rule_id: str
    severity: str  # "critical" | "high" | "info"
    location: str
    detail: str


def _matches_sensitive_filename(rel_path: str) -> Optional[str]:
    norm = rel_path.replace("\\", "/")
    if norm in ALLOWED_TEMPLATE_PATHS:
        return None
    for rule_id, pattern in SENSITIVE_FILENAME_PATTERNS:
        if pattern.search(norm):
            return rule_id
    return None


def scan_text(text: str, *, location_prefix: str, scope: str) -> List[Finding]:
    """Inspect text lines for hardcoded secrets without storing raw values."""
    findings: List[Finding] = []
    for idx, line in enumerate(text.splitlines(), start=1):
        for rule_id, pattern in CONTENT_SECRET_RULES:
            if pattern.search(line):
                findings.append(
                    Finding(
                        scope=scope,
                        rule_id=rule_id,
                        severity="critical",
                        location=f"{location_prefix}:{idx}",
                        detail="Potential credential pattern matched (value redacted).",
                    )
                )
    return findings


def _git_tracked_files(repo_root: Path) -> List[str]:
    try:
        proc = subprocess.run(
            ["git", "ls-files", "-z"],
            cwd=repo_root,
            capture_output=True,
            check=True,
        )
        raw = proc.stdout.decode("utf-8", errors="replace")
        return [item for item in raw.split("\0") if item]
    except Exception:
        return []


def scan_tracked_worktree(repo_root: Path) -> List[Finding]:
    """Scan all git-tracked files in the current workspace."""
    findings: List[Finding] = []
    tracked = _git_tracked_files(repo_root)
    for rel in tracked:
        norm = rel.replace("\\", "/")
        if (
            norm in {
                "scripts/secret_scan.py",
                "backend/firebase/functions/security.test.js",
            }
            or norm.startswith("backend/tests/")
        ):
            # Do not flag regex definitions inside the scanner or synthetic test vectors.
            continue

        file_rule = _matches_sensitive_filename(norm)
        if file_rule:
            findings.append(
                Finding(
                    scope="worktree",
                    rule_id=file_rule,
                    severity="critical",
                    location=norm,
                    detail="Sensitive credential filename is tracked in Git.",
                )
            )

        path = repo_root / rel
        if not path.is_file():
            continue
        if path.suffix.lower() not in TEXT_EXTENSIONS and path.name != ".gitignore":
            continue
        try:
            content = path.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue

        # Exempt example placeholder templates matching empty assignments.
        if norm in ALLOWED_TEMPLATE_PATHS:
            continue
        findings.extend(
            scan_text(content, location_prefix=norm, scope="worktree")
        )
    return findings


def scan_build_bundles(repo_root: Path) -> List[Finding]:
    """Verify compiled Mobile & Web outputs bundle zero Admin SDK / env secrets."""
    findings: List[Finding] = []
    bundle_roots = [
        repo_root / "apps" / "web" / "build" / "web",
        repo_root / "apps" / "mobile" / "build" / "app" / "outputs",
        repo_root / "apps" / "mobile" / "build" / "flutter_assets",
    ]
    for b_root in bundle_roots:
        if not b_root.exists():
            continue
        for path in b_root.rglob("*"):
            if not path.is_file():
                continue
            rel = str(path.relative_to(repo_root)).replace("\\", "/")
            rule = _matches_sensitive_filename(rel)
            if rule:
                findings.append(
                    Finding(
                        scope="bundle",
                        rule_id=rule,
                        severity="critical",
                        location=rel,
                        detail="Sensitive credential file found inside build output.",
                    )
                )
            if path.suffix.lower() in {".json", ".js", ".env", ".txt"} and path.stat().st_size < 5_000_000:
                try:
                    content = path.read_text(encoding="utf-8", errors="ignore")
                except OSError:
                    continue
                for rule_id, pattern in CONTENT_SECRET_RULES[:2]:
                    if pattern.search(content):
                        findings.append(
                            Finding(
                                scope="bundle",
                                rule_id=rule_id,
                                severity="critical",
                                location=rel,
                                detail="Service-account/private key marker detected inside build bundle.",
                            )
                        )
    return findings


def scan_git_history(repo_root: Path) -> List[Finding]:
    """Scan all reachable commits (`--all`) by path metadata without printing secrets."""
    findings: List[Finding] = []
    try:
        proc = subprocess.run(
            [
                "git",
                "log",
                "--all",
                "--name-status",
                "--format=__COMMIT__%H|%ai|%s",
            ],
            cwd=repo_root,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="ignore",
            check=True,
        )
    except Exception:
        return findings

    current_commit = "unknown"
    seen: set[Tuple[str, str]] = set()
    for raw_line in proc.stdout.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        if line.startswith("__COMMIT__"):
            current_commit = line.removeprefix("__COMMIT__")
            continue
        parts = line.split("\t", 1)
        if len(parts) != 2:
            continue
        status, rel_path = parts[0], parts[1].strip()
        if status.startswith("D"):
            continue
        file_rule = _matches_sensitive_filename(rel_path)
        if file_rule:
            key = (current_commit[:12], rel_path)
            if key not in seen:
                seen.add(key)
                findings.append(
                    Finding(
                        scope="git_history",
                        rule_id=file_rule,
                        severity="critical"
                        if "adminsdk" in rel_path.lower() or "service" in rel_path.lower()
                        else "high",
                        location=f"{current_commit[:12]}:{rel_path}",
                        detail=f"Credential path present in commit history ({current_commit}).",
                    )
                )
    return findings


def run_scan(
    repo_root: Path,
    *,
    include_history: bool = False,
    include_bundles: bool = True,
) -> List[Finding]:
    all_findings = scan_tracked_worktree(repo_root)
    if include_bundles:
        all_findings.extend(scan_build_bundles(repo_root))
    if include_history:
        all_findings.extend(scan_git_history(repo_root))
    return all_findings


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="ScholarBird secret hygiene scanner")
    parser.add_argument("--include-history", action="store_true", help="Scan all git commit history paths")
    parser.add_argument("--skip-bundles", action="store_true", help="Skip checking build output directories")
    parser.add_argument("--fail-on-worktree", action="store_true", help="Exit 2 if tracked/bundle findings exist")
    parser.add_argument("--fail-on-history", action="store_true", help="Exit 2 if git history findings exist")
    parser.add_argument("--json", action="store_true", help="Print JSON summary (metadata only)")
    args = parser.parse_args(argv)

    findings = run_scan(
        ROOT,
        include_history=args.include_history,
        include_bundles=not args.skip_bundles,
    )

    if args.json:
        print(json.dumps([asdict(f) for f in findings], indent=2))
    else:
        if not findings:
            print("SECRET_SCAN_OK: 0 findings in scanned scopes.")
        else:
            for f in findings:
                print(f"[{f.severity.upper()}][{f.scope}][{f.rule_id}] {f.location} - {f.detail}")

    worktree_or_bundle = [f for f in findings if f.scope in {"worktree", "bundle"}]
    history_hits = [f for f in findings if f.scope == "git_history"]

    if args.fail_on_worktree and worktree_or_bundle:
        return 2
    if args.fail_on_history and history_hits:
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
