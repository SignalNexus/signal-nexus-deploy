#!/bin/bash
# Fail closed when a copied runtime file no longer matches the caller source.
set -euo pipefail
root="${1:-.}"
required=(
  locale.yml
  month_target.yml
  ops_schedule.yml
  protective_exit.yml
  strategies.yml
  strategy_results.yml
  venues.yml
)
for name in "${required[@]}"; do
  src="$root/config/$name"
  dst="$root/.core/config/$name"
  if [[ ! -s "$src" || ! -s "$dst" ]]; then
    echo "$name is missing" >&2
    exit 1
  fi
  src_sha="$(sha256sum "$src" | awk '{print $1}')"
  dst_sha="$(sha256sum "$dst" | awk '{print $1}')"
  if [[ "$src_sha" != "$dst_sha" ]]; then
    echo "$name sha256 mismatch" >&2
    exit 1
  fi
done
if [[ -e "$root/config/roi_basis.yml" ]]; then
  if [[ ! -s "$root/.core/config/roi_basis.yml" ]]; then
    echo "roi_basis.yml was not copied" >&2
    exit 1
  fi
  src_sha="$(sha256sum "$root/config/roi_basis.yml" | awk '{print $1}')"
  dst_sha="$(sha256sum "$root/.core/config/roi_basis.yml" | awk '{print $1}')"
  if [[ "$src_sha" != "$dst_sha" ]]; then
    echo "roi_basis.yml sha256 mismatch" >&2
    exit 1
  fi
elif [[ -e "$root/.core/config/roi_basis.yml" ]]; then
  echo "roi_basis.yml must not appear unless the caller provided it" >&2
  exit 1
fi
echo config_hash_ok
