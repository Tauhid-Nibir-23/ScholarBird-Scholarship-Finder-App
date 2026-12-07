#!/usr/bin/env python3
"""ScholarBird Firebase deployment preflight and safety guard.

Runs non-destructive static checks across Firebase, Functions, Supabase policy
files, and client environment configs. Never prints secrets and refuses to
execute staging deployments against the production Firebase project.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PRODUCTION_PROJECT_ID = "scholarbird-6b7f3"
REQUIRED_SECRETS = (
    "GEMINI_API_KEY",
    "SSLCOMMERZ_STORE_ID",
    "SSLCOMMERZ_STORE_PASSWORD",
    "SUPABASE_URL",
    "SUPABASE_SERVICE_ROLE_KEY",
)


def resolve_project_id(firebaserc: dict, project_arg: str | None, env_name: str) -> str:
    """Resolve explicit project ID or alias from .firebaserc without guessing."""
    projects = firebaserc.get("projects") or {}
    if project_arg:
        return projects.get(project_arg, project_arg).strip()
    alias = "staging" if env_name == "staging" else "default"
    return str(projects.get(alias, "")).strip()


def run_preflight(
    *,
    target_env: str,
    project_arg: str | None = None,
    root: Path = ROOT,
    skip_subprocess: bool = False,
) -> tuple[bool, list[str], str]:
    """Validate Firebase/Supabase/Functions readiness without mutating external state."""
    messages: list[str] = []
    errors: list[str] = []

    firebaserc_path = root / ".firebaserc"
    firebase_json_path = root / "firebase.json"
    rules_path = root / "backend/firebase/firestore.rules"
    indexes_path = root / "backend/firebase/firestore.indexes.json"
    storage_rules_path = root / "backend/firebase/storage.rules"
    fn_pkg_path = root / "backend/firebase/functions/package.json"
    fn_index_path = root / "backend/firebase/functions/index.js"
    fn_env_example_path = root / "backend/firebase/functions/.env.example"
    supabase_sql_path = root / "backend/supabase/storage_policies.sql"
    prod_env_path = root / "config/env/production.json"
    staging_env_path = root / "config/env/staging.example.json"

    for p in (
        firebaserc_path,
        firebase_json_path,
        rules_path,
        indexes_path,
        storage_rules_path,
        fn_pkg_path,
        fn_index_path,
        fn_env_example_path,
        supabase_sql_path,
        prod_env_path,
        staging_env_path,
    ):
        if not p.exists():
            errors.append(f"Missing required deployment artifact: {p.relative_to(root)}")

    if errors:
        return False, errors, ""

    firebaserc = json.loads(firebaserc_path.read_text(encoding="utf-8"))
    firebase_cfg = json.loads(firebase_json_path.read_text(encoding="utf-8"))
    indexes_cfg = json.loads(indexes_path.read_text(encoding="utf-8"))
    fn_pkg = json.loads(fn_pkg_path.read_text(encoding="utf-8"))
    prod_env = json.loads(prod_env_path.read_text(encoding="utf-8"))

    resolved_project = resolve_project_id(firebaserc, project_arg, target_env)
    messages.append(f"Target environment: {target_env}")
    messages.append(
        f"Selected Firebase project: {resolved_project or '<UNCONFIGURED>'}"
    )

    if not resolved_project:
        errors.append(
            "No Firebase project resolved. For staging, add a 'staging' alias to .firebaserc or pass --project <staging-project-id>."
        )
    elif target_env == "staging" and resolved_project == PRODUCTION_PROJECT_ID:
        errors.append(
            f"SAFETY BLOCK: Refusing staging operation against production project '{PRODUCTION_PROJECT_ID}'."
        )

    for section in ("firestore", "hosting", "functions", "emulators"):
        if section not in firebase_cfg:
            errors.append(f"firebase.json missing '{section}' configuration.")

    idx_count = len(indexes_cfg.get("indexes") or [])
    override_count = len(indexes_cfg.get("fieldOverrides") or [])
    messages.append(
        f"Firestore indexes: {idx_count} composite indexes, {override_count} fieldOverrides"
    )
    if idx_count < 30 or override_count < 1:
        errors.append("firestore.indexes.json has fewer indexes/overrides than expected baseline.")

    if str((fn_pkg.get("engines") or {}).get("node", "")).strip() != "20":
        errors.append("backend/firebase/functions/package.json engines.node must be '20'.")

    sql_text = supabase_sql_path.read_text(encoding="utf-8")
    if "public = false" not in sql_text:
        errors.append("backend/supabase/storage_policies.sql does not enforce 'public = false'.")

    if str(prod_env.get("ENABLE_DEMO_FEATURES", "")).lower() != "false":
        errors.append("config/env/production.json must set ENABLE_DEMO_FEATURES to 'false'.")

    staging_env = json.loads(staging_env_path.read_text(encoding="utf-8"))
    if str(staging_env.get("ENABLE_DEMO_FEATURES", "")).lower() != "false":
        errors.append("config/env/staging.example.json must set ENABLE_DEMO_FEATURES to 'false'.")
    if "replace-me" in resolved_project or "replace-with" in resolved_project:
        errors.append("Resolved Firebase project ID still contains a placeholder value.")

    rules_text = rules_path.read_text(encoding="utf-8")
    for required_rule in ("payment_transactions", "match /{path=**}/members/{memberId}"):
        if required_rule not in rules_text:
            errors.append(f"firestore.rules missing required rule block: {required_rule}")

    if not skip_subprocess:
        node_check = subprocess.run(
            ["node", "--check", str(fn_index_path)],
            cwd=str(root),
            capture_output=True,
            text=True,
        )
        if node_check.returncode != 0:
            errors.append(f"Functions syntax check failed: {node_check.stderr.strip()}")
        else:
            messages.append("Cloud Functions syntax check (node --check): PASS")

        scan = subprocess.run(
            [sys.executable, str(root / "scripts/secret_scan.py"), "--fail-on-worktree"],
            cwd=str(root),
            capture_output=True,
            text=True,
        )
        if scan.returncode != 0:
            errors.append("Worktree secret scan reported a violation.")
        else:
            messages.append("Worktree secret scan: PASS")

    messages.append("Required Cloud Functions secrets (names only): " + ", ".join(REQUIRED_SECRETS))
    return len(errors) == 0, messages + [f"ERROR: {e}" for e in errors], resolved_project


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="ScholarBird Firebase deployment preflight and guarded deployer."
    )
    parser.add_argument(
        "--env",
        choices=("staging", "production"),
        default="staging",
        help="Deployment target environment (default: staging).",
    )
    parser.add_argument(
        "--project",
        default=None,
        help="Explicit Firebase project ID or .firebaserc alias.",
    )
    parser.add_argument(
        "--only",
        default="firestore:rules,firestore:indexes,functions,hosting",
        help="Firebase --only target list when deploying.",
    )
    parser.add_argument(
        "--preflight-only",
        action="store_true",
        help="Run validation checks only without executing firebase deploy (default unless --deploy is passed).",
    )
    parser.add_argument(
        "--deploy",
        action="store_true",
        help="Execute firebase deploy after preflight and explicit confirmation.",
    )
    parser.add_argument(
        "--confirm-project",
        default="",
        help="Must match the resolved Firebase project ID to permit --deploy.",
    )
    args = parser.parse_args(argv)

    ok, report_lines, resolved_project = run_preflight(
        target_env=args.env,
        project_arg=args.project,
    )
    for line in report_lines:
        print(line)

    if not ok:
        return 1

    deploy_cmd = ["firebase", "deploy", "--project", resolved_project, "--only", args.only]
    if args.preflight_only or not args.deploy:
        print(f"[DRY-RUN] Ready command: {' '.join(deploy_cmd)}")
        return 0

    if args.confirm_project.strip() != resolved_project:
        print(
            f"SAFETY BLOCK: --confirm-project '{args.confirm_project}' does not match '{resolved_project}'.",
            file=sys.stderr,
        )
        return 2

    expected_phrase = f"DEPLOY {resolved_project}"
    entered = input(f"Type '{expected_phrase}' to confirm deployment: ").strip()
    if entered != expected_phrase:
        print("Deployment aborted: confirmation phrase did not match.", file=sys.stderr)
        return 2

    result = subprocess.run(deploy_cmd, cwd=str(ROOT))
    return result.returncode


if __name__ == "__main__":
    raise SystemExit(main())
