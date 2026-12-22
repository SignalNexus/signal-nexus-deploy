#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'if [[ -f "$WORK/core.pid" ]]; then kill "$(cat "$WORK/core.pid")" 2>/dev/null || true; fi; rm -rf "$WORK"' EXIT

echo "=== SHELL SYNTAX ==="
bash -n "$ROOT/render-build.sh"
bash -n "$ROOT/.github/scripts/release_ci.sh"
bash -n "$ROOT/.github/scripts/negative_tests.sh"
bash -n "$ROOT/.github/scripts/check_public_core_boundary.sh"
bash -n "$ROOT/.github/scripts/verify_config_hashes.sh"

echo "=== README COMMUNITY PATH ==="
grep -Fq "Community Deployment Guide" "$ROOT/README.md"
grep -Fq "Community Deployment Guide" "$ROOT/README_JA.md"
grep -Fq "## Troubleshooting" "$ROOT/README.md"
grep -Fq "## Troubleshooting" "$ROOT/README_JA.md"
grep -Fq "## Uninstall" "$ROOT/README.md"
grep -Fq "## Uninstall" "$ROOT/README_JA.md"
grep -Fq "## Costs" "$ROOT/README.md"
grep -Fq "## Costs" "$ROOT/README_JA.md"
grep -Fq "roi_basis.yml" "$ROOT/README.md"
grep -Fq "roi_basis.yml" "$ROOT/README_JA.md"
if grep -Fq "Local dry-run" "$ROOT/README.md" || grep -Fq "Local dry-run" "$ROOT/README_JA.md"; then
  echo "README must not add a local dry-run onboarding path" >&2
  exit 1
fi
if grep -Fq "## Local dry-run" "$ROOT/README.md"; then
  echo "README must not add a local dry-run onboarding path" >&2
  exit 1
fi
echo readme_community_path_ok

echo "=== CORE-PIN FORMAT ==="
pin="$(tr -d '[:space:]' < "$ROOT/core-pin")"
if [[ ! "$pin" =~ ^[0-9a-f]{40}$ ]]; then
  echo "core-pin must be 40 hex characters" >&2
  exit 1
fi
if ! grep -Fq "$pin" "$ROOT/.github/workflows/deploy.yml"; then
  echo "deploy.yml does not use the core-pin commit" >&2
  exit 1
fi

echo "=== SECRET / AUTHOR PATH SCAN ==="
python3 "$ROOT/.github/scripts/secret_scan.py"
if [[ -d "$ROOT/ops" ]]; then
  echo "author runtime directory is present" >&2
  exit 1
fi

echo "=== CONFIG EXAMPLES ==="
python3 -m pip install -q pyyaml
for name in locale month_target ops_schedule protective_exit strategies strategy_results venues roi_basis; do
  example="$ROOT/config/examples/${name}.yml.example"
  test -s "$example"
  python3 - "$example" <<'PY'
import sys, yaml
from pathlib import Path
path = Path(sys.argv[1])
loaded = yaml.safe_load(path.read_text(encoding="utf-8"))
if loaded in (None, {}, []):
    raise SystemExit(f"empty example: {path}")
print(f"example_ok {path.name}")
PY
done
test ! -e "$ROOT/config/venues.yml"

prepare_caller() {
  local dest="$1"
  rm -rf "$dest"
  mkdir -p "$dest"
  tar -C "$ROOT" --exclude .git --exclude .core -cf - . | tar -C "$dest" -xf -
  for name in locale month_target ops_schedule protective_exit strategies strategy_results venues; do
    cp "$dest/config/examples/${name}.yml.example" "$dest/config/${name}.yml"
  done
}

echo "=== CLEAN BUILD WITHOUT OPTIONAL ROI ==="
prepare_caller "$WORK/caller"
(cd "$WORK/caller" && bash render-build.sh)
test "$(git -C "$WORK/caller/.core" rev-parse HEAD)" = "$pin"
test ! -d "$WORK/caller/.core/ops"
test ! -d "$WORK/caller/ops"
for name in locale.yml month_target.yml ops_schedule.yml protective_exit.yml strategies.yml strategy_results.yml venues.yml; do
  test -s "$WORK/caller/.core/config/$name"
  src="$(sha256sum "$WORK/caller/config/$name" | awk '{print $1}')"
  dst="$(sha256sum "$WORK/caller/.core/config/$name" | awk '{print $1}')"
  test "$src" = "$dst"
done
test ! -e "$WORK/caller/.core/config/roi_basis.yml"
bash "$ROOT/.github/scripts/verify_config_hashes.sh" "$WORK/caller"
echo clean_build_without_roi_ok

echo "=== OPTIONAL ROI MISSING: CORE STARTS ==="
python3 -m pip install -q -r "$WORK/caller/.core/requirements.txt"
export EXECUTION_MODE=dry_run
export KILL_SWITCH=false
export WEBHOOK_SECRET=release-ci-webhook-secret-01
export ANALYTICS_API_SECRET=release-ci-analytics-secret
unset ANALYTICS_API_URL || true
unset SIGNAL_NEXUS_CONFIG_DIR || true
(
  cd "$WORK/caller/.core"
  python3 -m uvicorn app.main:app --host 127.0.0.1 --port 18200 >"$WORK/core-noroi.log" 2>&1 &
  echo $! > "$WORK/core.pid"
)
ok=0
for i in $(seq 1 50); do
  if curl -fsS http://127.0.0.1:18200/health >/dev/null 2>&1; then
    ok=1
    break
  fi
  sleep 0.25
done
if [[ "$ok" != 1 ]]; then
  echo OPTIONAL_MISSING_HEALTH_FAILED
  cat "$WORK/core-noroi.log"
  exit 1
fi
echo "OPTIONAL_MISSING_HEALTH=$(curl -fsS http://127.0.0.1:18200/health)"
kill "$(cat "$WORK/core.pid")"
rm -f "$WORK/core.pid"

echo "=== OPTIONAL ROI COPY ==="
cp "$WORK/caller/config/examples/roi_basis.yml.example" "$WORK/caller/config/roi_basis.yml"
(cd "$WORK/caller" && bash render-build.sh)
test -s "$WORK/caller/.core/config/roi_basis.yml"
src="$(sha256sum "$WORK/caller/config/roi_basis.yml" | awk '{print $1}')"
dst="$(sha256sum "$WORK/caller/.core/config/roi_basis.yml" | awk '{print $1}')"
test "$src" = "$dst"
bash "$ROOT/.github/scripts/verify_config_hashes.sh" "$WORK/caller"
echo optional_roi_copy_ok

echo "=== DEPENDENCY INSTALL AND YAML LOAD ==="
(
  cd "$WORK/caller/.core"
  unset SIGNAL_NEXUS_CONFIG_DIR || true
  python3 - <<'PY'
from pathlib import Path
from app.config_dir import config_dir
from app.venues import load_venues
from app.execution.router import load_strategies
from app.portal_data import read_venue_capital
resolved = config_dir().resolve()
expected = Path(".core/config")
# cwd is .core, so config_dir is .core/config
if resolved != Path("config").resolve():
    raise SystemExit(f"unexpected config dir: {resolved}")
print("venue_count", len(load_venues()))
print("strategy_count", len(load_strategies()))
print("roi_ranges", len(read_venue_capital()))
print("config_validation_ok")
PY
)

echo "=== CORE HEALTH / DRY-RUN ==="
export EXECUTION_MODE=dry_run
export KILL_SWITCH=false
export WEBHOOK_SECRET=release-ci-webhook-secret-01
export ANALYTICS_API_SECRET=release-ci-analytics-secret
unset ANALYTICS_API_URL || true
unset SIGNAL_NEXUS_CONFIG_DIR || true
(
  cd "$WORK/caller/.core"
  python3 -m uvicorn app.main:app --host 127.0.0.1 --port 18201 >"$WORK/core.log" 2>&1 &
  echo $! > "$WORK/core.pid"
)
ok=0
for i in $(seq 1 50); do
  if curl -fsS http://127.0.0.1:18201/health >/dev/null 2>&1; then
    ok=1
    break
  fi
  sleep 0.25
done
if [[ "$ok" != 1 ]]; then
  echo HEALTH_FAILED
  cat "$WORK/core.log"
  exit 1
fi
echo "HEALTH=$(curl -fsS http://127.0.0.1:18201/health)"
BAR="$(python3 - <<'PY'
from datetime import datetime, timezone
print(datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00","Z"))
PY
)"
code="$(curl -sS -o "$WORK/dry.json" -w "%{http_code}" -X POST http://127.0.0.1:18201/webhook -H "Content-Type: application/json" -d "{\"secret\":\"release-ci-webhook-secret-01\",\"strategy_id\":\"example-btc-spot\",\"symbol\":\"BTC/USDT\",\"action\":\"BUY\",\"bar_time\":\"$BAR\",\"client_order_id\":\"ci-dry-1\"}")"
echo "DRYRUN_HTTP=$code BODY=$(cat "$WORK/dry.json")"
test "$code" = 200
grep -q dry_run "$WORK/dry.json"
kill "$(cat "$WORK/core.pid")"
echo RELEASE_CI_DONE
