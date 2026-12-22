#!/bin/bash
# Fetch the pinned public core and copy this repository's config files into it.
set -euo pipefail
cd "$(dirname "$0")"

pin="$(tr -d '[:space:]' < core-pin)"
if [[ ! "$pin" =~ ^[0-9a-f]{40}$ ]]; then
  echo "core-pin must be 40 hex characters" >&2
  exit 1
fi

# Caller runtime lives in config/. A sibling ops/runtime registry is not part of
# this template and must not become an implicit Core config source.
if [[ -e ops/runtime || -e ../ops/runtime ]]; then
  echo "ops/runtime is not a caller config path" >&2
  exit 1
fi

required=(
  locale.yml
  month_target.yml
  ops_schedule.yml
  protective_exit.yml
  strategies.yml
  strategy_results.yml
  venues.yml
)
optional=(
  roi_basis.yml
)

allowed_live=("${required[@]}" "${optional[@]}")
shopt -s nullglob
for path in config/*.yml; do
  base="$(basename "$path")"
  known=0
  for name in "${allowed_live[@]}"; do
    if [[ "$base" == "$name" ]]; then
      known=1
      break
    fi
  done
  if [[ "$known" != 1 ]]; then
    echo "unexpected config path: $path" >&2
    exit 1
  fi
done
shopt -u nullglob

for name in "${required[@]}"; do
  if [[ ! -s "config/$name" ]]; then
    echo "$name is missing" >&2
    exit 1
  fi
done

if [[ -e config/roi_basis.yml && ! -s config/roi_basis.yml ]]; then
  echo "roi_basis.yml is empty" >&2
  exit 1
fi

if ! python3 -c "import yaml" >/dev/null 2>&1; then
  python3 -m pip install -q pyyaml
fi
python3 - "${required[@]}" <<'PY'
import sys
from pathlib import Path
import yaml

names = sys.argv[1:]
optional = Path("config/roi_basis.yml")
paths = [Path("config") / name for name in names]
if optional.is_file():
    paths.append(optional)
for path in paths:
    try:
        loaded = yaml.safe_load(path.read_text(encoding="utf-8"))
    except yaml.YAMLError as exc:
        raise SystemExit(f"{path.name} is invalid YAML: {exc}") from exc
    if loaded in (None, {}, []):
        raise SystemExit(f"{path.name} is empty")
PY

rm -rf .core
git init -q .core
git -C .core remote add origin https://github.com/SignalNexus/signal-nexus.git
if ! git -C .core fetch --depth 1 origin "$pin"; then
  echo "public core fetch failed" >&2
  exit 1
fi
git -C .core checkout --detach --quiet FETCH_HEAD
bash .github/scripts/check_public_core_boundary.sh .core
mkdir -p .core/config

copy_one() {
  local name="$1"
  cp "config/$name" ".core/config/$name"
  local src dst
  src="$(sha256sum "config/$name" | awk '{print $1}')"
  dst="$(sha256sum ".core/config/$name" | awk '{print $1}')"
  if [[ "$src" != "$dst" ]]; then
    echo "$name sha256 mismatch" >&2
    exit 1
  fi
  echo "$name sha256 ${dst}"
}

for name in "${required[@]}"; do
  copy_one "$name"
done

if [[ -s config/roi_basis.yml ]]; then
  copy_one roi_basis.yml
elif [[ -e .core/config/roi_basis.yml ]]; then
  echo "roi_basis.yml must not appear unless the caller provided it" >&2
  exit 1
fi
