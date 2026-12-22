"""Fail if the deploy template contains credential material or author runtime paths."""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SKIP_DIRS = {".git", ".core", "__pycache__", ".venv"}
FORBIDDEN_NAMES = {".env", "credentials.json", "service-account.json"}
PATTERNS = (
    re.compile(r"BEGIN (RSA |OPENSSH |EC )?PRIVATE KEY"),
    re.compile(r"AKIA[0-9A-Z]{16}"),
    re.compile(r"ghp_[A-Za-z0-9]{20,}"),
    re.compile(r"gho_[A-Za-z0-9]{20,}"),
    re.compile(r"github_pat_[A-Za-z0-9_]{20,}"),
)
AUTHOR_MARKERS = (
    "/home/dev/projects",
    "SoriRodriguez/signal-nexus-dev",
    "ops/runtime",
)


def main() -> int:
    findings: list[str] = []
    if (ROOT / "ops").exists():
        findings.append("ops directory is present")
    for path in ROOT.rglob("*"):
        if any(part in SKIP_DIRS for part in path.parts):
            continue
        if not path.is_file():
            continue
        rel = path.relative_to(ROOT).as_posix()
        if path.name in FORBIDDEN_NAMES:
            findings.append(f"forbidden file {rel}")
            continue
        if path.stat().st_size > 1_000_000:
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        for pattern in PATTERNS:
            if pattern.search(text):
                findings.append(f"secret pattern in {rel}")
                break
        if rel.startswith(".github/scripts/"):
            continue
        for marker in AUTHOR_MARKERS:
            if marker in text and rel not in {"README.md", "README_JA.md", "render-build.sh"}:
                findings.append(f"author marker {marker} in {rel}")
                break
    if findings:
        print("\n".join(findings))
        return 1
    print("secret_scan_ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
