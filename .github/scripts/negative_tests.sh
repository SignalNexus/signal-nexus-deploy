#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'if [[ -f "$WORK/core.pid" ]]; then kill "$(cat "$WORK/core.pid")" 2>/dev/null || true; fi; rm -rf "$WORK"' EXIT

prepare_caller() {
  local dest="$1"
  rm -rf "$dest"
  mkdir -p "$dest"
  tar -C "$ROOT" --exclude .git --exclude .core -cf - . | tar -C "$dest" -xf -
  for name in locale month_target ops_schedule protective_exit strategies strategy_results venues; do
    cp "$dest/config/examples/${name}.yml.example" "$dest/config/${name}.yml"
  done
}

expect_fail() {
  local label="$1"
  shift
  if "$@"; then
    echo "NEGATIVE_FAILED_TO_REFUSE $label" >&2
    exit 1
  fi
  echo "REFUSED $label"
}

echo "=== A INVALID CORE-PIN ==="
prepare_caller "$WORK/a"
printf '%s\n' 'not-a-pin' > "$WORK/a/core-pin"
expect_fail invalid_pin bash -lc "cd '$WORK/a' && bash render-build.sh"

echo "=== B MISSING REQUIRED CONFIG ==="
prepare_caller "$WORK/b"
rm -f "$WORK/b/config/venues.yml"
expect_fail missing_required bash -lc "cd '$WORK/b' && bash render-build.sh"

echo "=== C MISSING OPTIONAL CONFIG ==="
prepare_caller "$WORK/c"
(cd "$WORK/c" && bash render-build.sh)
test ! -e "$WORK/c/.core/config/roi_basis.yml"
python3 -m pip install -q -r "$WORK/c/.core/requirements.txt"
export EXECUTION_MODE=dry_run
export KILL_SWITCH=false
export WEBHOOK_SECRET=release-ci-webhook-secret-01
export ANALYTICS_API_SECRET=release-ci-analytics-secret
unset ANALYTICS_API_URL || true
unset SIGNAL_NEXUS_CONFIG_DIR || true
(
  cd "$WORK/c/.core"
  python3 -m uvicorn app.main:app --host 127.0.0.1 --port 18221 >"$WORK/c.log" 2>&1 &
  echo $! > "$WORK/core.pid"
)
ok=0
for i in $(seq 1 50); do
  if curl -fsS http://127.0.0.1:18221/health >/dev/null 2>&1; then
    ok=1
    break
  fi
  sleep 0.25
done
if [[ "$ok" != 1 ]]; then
  echo OPTIONAL_MISSING_HEALTH_FAILED
  cat "$WORK/c.log"
  exit 1
fi
echo "OPTIONAL_MISSING_ALLOWED roi_basis HEALTH=$(curl -fsS http://127.0.0.1:18221/health)"
kill "$(cat "$WORK/core.pid")"
rm -f "$WORK/core.pid"

echo "=== C2 EMPTY OPTIONAL CONFIG ==="
prepare_caller "$WORK/c2"
: > "$WORK/c2/config/roi_basis.yml"
expect_fail empty_optional bash -lc "cd '$WORK/c2' && bash render-build.sh"

echo "=== D INVALID YAML ==="
prepare_caller "$WORK/d"
printf '%s\n' '{ this is not valid yaml' > "$WORK/d/config/venues.yml"
expect_fail invalid_yaml bash -lc "cd '$WORK/d' && bash render-build.sh"

echo "=== E AUTHOR OPS/RUNTIME PRESENT ==="
prepare_caller "$WORK/e"
mkdir -p "$WORK/e/ops/runtime"
printf '%s\n' 'venues: []' > "$WORK/e/ops/runtime/venues.yml"
expect_fail author_runtime bash -lc "cd '$WORK/e' && bash render-build.sh"

echo "=== F PUBLIC CORE CONTAINS OPS ==="
mkdir -p "$WORK/f/.core/ops"
expect_fail public_core_ops bash "$ROOT/.github/scripts/check_public_core_boundary.sh" "$WORK/f/.core"

echo "=== G PUBLIC CORE CONTAINS CONFIG ==="
mkdir -p "$WORK/g/.core/config"
expect_fail public_core_config bash "$ROOT/.github/scripts/check_public_core_boundary.sh" "$WORK/g/.core"

echo "=== H SECRET-LIKE VALUE IN ARTIFACT ==="
prepare_caller "$WORK/h"
printf '%s %s %s\n' BEGIN RSA 'PRIVATE KEY' > "$WORK/h/planted.txt"
expect_fail secret_like python3 "$WORK/h/.github/scripts/secret_scan.py"

echo "=== I CONFIG HASH MISMATCH ==="
prepare_caller "$WORK/i"
(cd "$WORK/i" && bash render-build.sh)
printf '%s\n' 'tampered: true' >> "$WORK/i/.core/config/venues.yml"
expect_fail hash_mismatch bash "$ROOT/.github/scripts/verify_config_hashes.sh" "$WORK/i"

echo "=== J PUBLIC CORE FETCH FAILURE ==="
prepare_caller "$WORK/j"
printf '%s\n' 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' > "$WORK/j/core-pin"
expect_fail fetch_failure bash -lc "cd '$WORK/j' && bash render-build.sh"

echo "=== K DUPLICATE CONFIG SOURCE ==="
prepare_caller "$WORK/k"
mkdir -p "$WORK/k/ops/runtime"
cp "$WORK/k/config/venues.yml" "$WORK/k/ops/runtime/venues.yml"
expect_fail duplicate_source bash -lc "cd '$WORK/k' && bash render-build.sh"

echo "=== L UNEXPECTED CONFIG PATH ==="
prepare_caller "$WORK/l"
printf '%s\n' 'extra: true' > "$WORK/l/config/extra.yml"
expect_fail unexpected_path bash -lc "cd '$WORK/l' && bash render-build.sh"

echo "=== M OPTIONAL COMPONENT MISSING ==="
prepare_caller "$WORK/m"
(cd "$WORK/m" && bash render-build.sh)
test ! -d "$WORK/m/fundamental"
test ! -d "$WORK/m/control"
test ! -d "$WORK/m/technical"
echo "OPTIONAL_COMPONENT_MISSING_CORE_BUILD_OK"

echo "=== N/O/P CORE REFUSALS ==="
prepare_caller "$WORK/core"
(cd "$WORK/core" && bash render-build.sh)
python3 -m pip install -q -r "$WORK/core/.core/requirements.txt"
export EXECUTION_MODE=dry_run
export KILL_SWITCH=false
export WEBHOOK_SECRET=release-ci-webhook-secret-01
export ANALYTICS_API_SECRET=release-ci-analytics-secret
unset ANALYTICS_API_URL || true
unset SIGNAL_NEXUS_CONFIG_DIR || true
(
  cd "$WORK/core/.core"
  python3 -m uvicorn app.main:app --host 127.0.0.1 --port 18211 >"$WORK/core.log" 2>&1 &
  echo $! > "$WORK/core.pid"
)
ok=0
for i in $(seq 1 50); do
  if curl -fsS http://127.0.0.1:18211/health >/dev/null 2>&1; then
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
BAR="$(python3 - <<'PY'
from datetime import datetime, timezone
print(datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00","Z"))
PY
)"
code401="$(curl -sS -o "$WORK/401.json" -w "%{http_code}" -X POST http://127.0.0.1:18211/webhook -H "Content-Type: application/json" -d "{\"secret\":\"wrong-secret-0123456789abcd\",\"strategy_id\":\"example-btc-spot\",\"symbol\":\"BTC/USDT\",\"action\":\"BUY\",\"bar_time\":\"$BAR\",\"client_order_id\":\"ci-neg-1\"}")"
echo "UNAUTH_HTTP=$code401"
test "$code401" = 401
kill "$(cat "$WORK/core.pid")"
rm -f "$WORK/core.pid"

python3 - <<PY
from pathlib import Path
p = Path("$WORK/core/.core/config/venues.yml")
text = p.read_text(encoding="utf-8").replace("enabled: true", "enabled: false", 1)
p.write_text(text, encoding="utf-8")
PY
(
  cd "$WORK/core/.core"
  python3 -m uvicorn app.main:app --host 127.0.0.1 --port 18212 >"$WORK/disabled.log" 2>&1 &
  echo $! > "$WORK/core.pid"
)
ok=0
for i in $(seq 1 50); do
  if curl -fsS http://127.0.0.1:18212/health >/dev/null 2>&1; then
    ok=1
    break
  fi
  sleep 0.25
done
test "$ok" = 1
code422="$(curl -sS -o "$WORK/422.json" -w "%{http_code}" -X POST http://127.0.0.1:18212/webhook -H "Content-Type: application/json" -d "{\"secret\":\"release-ci-webhook-secret-01\",\"strategy_id\":\"example-btc-spot\",\"symbol\":\"BTC/USDT\",\"action\":\"BUY\",\"bar_time\":\"$BAR\",\"client_order_id\":\"ci-neg-2\"}")"
echo "DISABLED_HTTP=$code422 BODY=$(cat "$WORK/422.json")"
test "$code422" = 422
kill "$(cat "$WORK/core.pid")"
rm -f "$WORK/core.pid"

cp "$WORK/core/config/venues.yml" "$WORK/core/.core/config/venues.yml"
export KILL_SWITCH=true
(
  cd "$WORK/core/.core"
  python3 -m uvicorn app.main:app --host 127.0.0.1 --port 18213 >"$WORK/kill.log" 2>&1 &
  echo $! > "$WORK/core.pid"
)
ok=0
for i in $(seq 1 50); do
  if curl -fsS http://127.0.0.1:18213/health >/dev/null 2>&1; then
    ok=1
    break
  fi
  sleep 0.25
done
test "$ok" = 1
codekill="$(curl -sS -o "$WORK/kill.json" -w "%{http_code}" -X POST http://127.0.0.1:18213/webhook -H "Content-Type: application/json" -d "{\"secret\":\"release-ci-webhook-secret-01\",\"strategy_id\":\"example-btc-spot\",\"symbol\":\"BTC/USDT\",\"action\":\"BUY\",\"bar_time\":\"$BAR\",\"client_order_id\":\"ci-neg-3\"}")"
echo "KILL_HTTP=$codekill BODY=$(cat "$WORK/kill.json")"
test "$codekill" = 200
grep -q killed "$WORK/kill.json"
kill "$(cat "$WORK/core.pid")"
echo NEGATIVE_TESTS_DONE
