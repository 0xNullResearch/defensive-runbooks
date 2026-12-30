#!/usr/bin/env python3
"""Static repository checks; these do not replace execution in a disposable lab."""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent
MARKDOWN_LINK = re.compile(r"!?\[[^\]]*\]\(([^)]+)\)")
BASH_BLOCK = re.compile(r"```bash\s*\n(.*?)```", re.DOTALL)
SECRET_PATTERNS = {
    "private key": re.compile(r"-----BEGIN (?:[A-Z]+ )?PRIVATE KEY-----"),
    "GitHub token": re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,})\b"),
    "AWS access key": re.compile(r"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b"),
}


def check_markdown(path: Path, errors: list[str]) -> None:
    relative = path.relative_to(ROOT)
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as exc:
        errors.append(f"{relative}: cannot read UTF-8 Markdown: {exc}")
        return
    for line_number, line in enumerate(text.splitlines(), start=1):
        if line != line.rstrip():
            errors.append(f"{relative}:{line_number}: trailing whitespace")
        if "<<<<<<<" in line or "=======" in line or ">>>>>>>" in line:
            errors.append(f"{relative}:{line_number}: merge conflict marker")
    for label, pattern in SECRET_PATTERNS.items():
        if pattern.search(text):
            errors.append(f"{relative}: high-confidence {label} pattern")
    for target in MARKDOWN_LINK.findall(text):
        target = target.strip()
        if not target or target.startswith(("http://", "https://", "mailto:", "#")):
            continue
        file_target = unquote(target.split("#", 1)[0].split("?", 1)[0])
        if not file_target:
            continue
        resolved = (path.parent / file_target).resolve()
        try:
            resolved.relative_to(ROOT)
        except ValueError:
            errors.append(f"{relative}: link leaves repository: {target}")
            continue
        if not resolved.exists():
            errors.append(f"{relative}: broken local link: {target}")
    for index, block in enumerate(BASH_BLOCK.findall(text), start=1):
        result = subprocess.run(
            ["bash", "-n"],
            input=block,
            text=True,
            capture_output=True,
            check=False,
        )
        if result.returncode:
            detail = result.stderr.strip().replace("\n", " | ")
            errors.append(f"{relative}: bash block {index} syntax error: {detail}")


def check_traefik_invariants(errors: list[str]) -> None:
    path = ROOT / "runbooks" / "traefik-file-provider.md"
    text = path.read_text(encoding="utf-8")
    required = (
        "read_only: true",
        "cap_drop: [ALL]",
        "no-new-privileges:true",
        "image: traefik:v3.8.3",
        "acme-staging-v02.api.letsencrypt.org/directory",
    )
    for value in required:
        if value not in text:
            errors.append(f"traefik runbook: missing safety invariant: {value}")
    forbidden_patterns = {
        "Docker socket volume": r"(?m)^\s*-\s*['\"]?/var/run/docker\.sock",
        "privileged container": r"(?m)^\s*privileged:\s*true\s*$",
        "floating latest image": r"(?m)^\s*image:\s*\S+:latest\s*$",
    }
    for label, pattern in forbidden_patterns.items():
        if re.search(pattern, text):
            errors.append(f"traefik runbook: forbidden {label}")


def main() -> int:
    errors: list[str] = []
    markdown_files = sorted(ROOT.rglob("*.md"))
    for path in markdown_files:
        if ".git" not in path.relative_to(ROOT).parts:
            check_markdown(path, errors)
    check_traefik_invariants(errors)
    for script in sorted((ROOT / "tools").glob("*.sh")):
        result = subprocess.run(["bash", "-n", str(script)], capture_output=True, text=True, check=False)
        if result.returncode:
            errors.append(f"{script.relative_to(ROOT)}: {result.stderr.strip()}")
    if errors:
        for error in errors:
            print(f"FAIL: {error}", file=sys.stderr)
        print(f"Static validation failed with {len(errors)} error(s)", file=sys.stderr)
        return 1
    print(f"PASS: {len(markdown_files)} Markdown files checked")
    print("PASS: local links, bash syntax, secret patterns, and Traefik invariants checked")
    print("INFO: static validation does not establish lab-validated or production-validated status")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
