#!/usr/bin/env python3
"""Cross-repository validation for YAML manifests, Markdown links, Mermaid syntax, and ROADMAP paths."""

from __future__ import annotations

import os
import pathlib
import re
import stat
import sys

import yaml

ROOT = pathlib.Path(__file__).resolve().parents[2]
SUBMODULES = [
    "01-gpu-cluster-blueprint",
    "02-llm-serving-stack",
    "03-distributed-finetuning",
    "04-production-reliability-finops",
]
IGNORED_PARTS = {".git", ".venv", ".pytest_cache", ".ruff_cache", ".terraform", ".tofu"}
SYSTEM_PREFIXES = ("http", "dev/", "etc/", "tmp/", "var/", "proc/", "sys/", "usr/", "opt/")


def _is_ignored(path: pathlib.Path) -> bool:
    return any(part in IGNORED_PARTS for part in path.parts)


def validate_yaml() -> int:
    count = 0
    errors: list[str] = []
    for path in list(ROOT.rglob("*.yaml")) + list(ROOT.rglob("*.yml")):
        if _is_ignored(path):
            continue
        count += 1
        try:
            list(yaml.safe_load_all(path.read_text(encoding="utf-8")))
        except Exception as exc:  # noqa: BLE001
            errors.append(f"{path.relative_to(ROOT)}: {exc}")
    if errors:
        raise RuntimeError("YAML validation errors:\n" + "\n".join(errors))
    print(f"[OK] Parsed {count} YAML manifests cleanly across workspace and submodules.")
    return count


def validate_markdown_and_mermaid() -> tuple[int, int]:
    link_count = 0
    mermaid_count = 0
    errors: list[str] = []

    for md in sorted(ROOT.rglob("*.md")):
        if _is_ignored(md):
            continue
        text = md.read_text(encoding="utf-8", errors="ignore")

        for m in re.finditer(r"\[[^\]]+\]\(([^)]+)\)", text):
            target = m.group(1).split("#")[0].strip()
            if not target or target.startswith(("http://", "https://", "mailto:", "file://")):
                continue
            link_count += 1
            resolved = (md.parent / target).resolve()
            if not resolved.exists():
                errors.append(f"Broken link in {md.relative_to(ROOT)} -> {target}")

        for idx, block in enumerate(
            re.findall(r"```mermaid\n(.*?)```", text, re.DOTALL), start=1
        ):
            mermaid_count += 1
            if "<br" in block.lower() or "<b>" in block.lower():
                errors.append(f"HTML tag in Mermaid block {idx} of {md.relative_to(ROOT)}")
            for line in block.splitlines():
                for match in re.finditer(r'\[([^"\]]+)\]', line):
                    if any(ch in match.group(1) for ch in "()"):
                        errors.append(
                            f"Unquoted parentheses in Mermaid ({md.relative_to(ROOT)}): {line.strip()}"
                        )

    if errors:
        raise RuntimeError("Markdown/Mermaid validation errors:\n" + "\n".join(errors))
    print(f"[OK] Verified {link_count} local Markdown links and {mermaid_count} Mermaid diagrams.")
    return link_count, mermaid_count


def validate_roadmap_paths() -> int:
    roadmap = (ROOT / "ROADMAP.md").read_text(encoding="utf-8")
    candidates = sorted(set(re.findall(r"`([a-zA-Z0-9_.-]+/[a-zA-Z0-9_./-]+\.[a-zA-Z0-9]+)`", roadmap)))
    missing: list[str] = []
    for cand in candidates:
        if cand.startswith(SYSTEM_PREFIXES):
            continue
        found = (ROOT / cand).exists() or any((ROOT / sub / cand).exists() for sub in SUBMODULES)
        if not found:
            missing.append(cand)
    if missing:
        raise RuntimeError(f"Missing paths referenced in ROADMAP.md: {missing}")
    print(f"[OK] Verified {len(candidates)} file references in ROADMAP.md.")
    return len(candidates)


def validate_shebang_executables() -> int:
    checked = 0
    errors: list[str] = []
    for path in sorted(ROOT.rglob("*.py")):
        if _is_ignored(path):
            continue
        first_line = path.read_text(encoding="utf-8", errors="ignore").splitlines()[:1]
        if first_line and first_line[0].startswith("#!"):
            checked += 1
            if not (os.stat(path).st_mode & stat.S_IXUSR):
                errors.append(str(path.relative_to(ROOT)))
    if errors:
        raise RuntimeError(
            "Python scripts with shebang must be executable (ruff EXE001): " + ", ".join(errors)
        )
    print(f"[OK] Verified executable bits on {checked} shebang Python scripts.")
    return checked


def main() -> int:
    try:
        validate_yaml()
        validate_markdown_and_mermaid()
        validate_roadmap_paths()
        validate_shebang_executables()
    except RuntimeError as exc:
        print(f"[ERROR] {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
