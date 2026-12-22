#!/bin/bash
# Fail closed when a fetched public Core tree ships author runtime or config.
set -euo pipefail
core_dir="${1:-.core}"
if [[ -d "$core_dir/ops" || -d "$core_dir/config" ]]; then
  echo "public core must not ship ops or config" >&2
  exit 1
fi
