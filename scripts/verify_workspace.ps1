$ErrorActionPreference = 'Stop'
python scripts/secret_scan.py --include-history --fail-on-worktree
flutter pub get
dart format --output=none --set-exit-if-changed apps/mobile/lib apps/web/lib apps/desktop/lib packages test
flutter analyze --no-fatal-infos packages apps
flutter test
node --check backend/firebase/functions/index.js
node --test backend/firebase/functions/security.test.js
python -m pytest backend/tests -q
