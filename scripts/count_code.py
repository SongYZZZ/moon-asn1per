#!/usr/bin/env python3
"""
Count effective (non-empty, non-comment) MoonBit source lines in SongYZZZ/moon-asn1per,
categorized by core / tests / cli / examples, excluding _build and .mooncakes.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXCLUDE_DIRS = {"_build", ".mooncakes", "target", ".git", "__pycache__"}


def count_effective_lines(path: Path) -> tuple[int, int]:
    total = 0
    effective = 0
    in_block = False
    for raw in path.read_text(encoding="utf-8").splitlines():
        total += 1
        line = raw.strip()
        if not line:
            continue
        if in_block:
            if "*/" in line:
                in_block = False
            continue
        if line.startswith("/*"):
            if "*/" not in line[2:]:
                in_block = True
            continue
        if line.startswith("//"):
            continue
        effective += 1
    return total, effective


def classify(rel: Path) -> str:
    parts = rel.parts
    if parts[0] == "cmd":
        return "cli"
    if parts[0] == "examples":
        return "examples"
    if rel.name.endswith("_test.mbt"):
        return "tests"
    return "core"


def main() -> int:
    buckets: dict[str, dict[str, int]] = {
        "core": {"files": 0, "total_lines": 0, "effective_lines": 0},
        "tests": {"files": 0, "total_lines": 0, "effective_lines": 0},
        "cli": {"files": 0, "total_lines": 0, "effective_lines": 0},
        "examples": {"files": 0, "total_lines": 0, "effective_lines": 0},
    }
    per_file: list[dict[str, object]] = []

    for path in sorted(ROOT.rglob("*.mbt")):
        rel = path.relative_to(ROOT)
        if any(part in EXCLUDE_DIRS for part in rel.parts):
            continue
        total, eff = count_effective_lines(path)
        cat = classify(rel)
        buckets[cat]["files"] += 1
        buckets[cat]["total_lines"] += total
        buckets[cat]["effective_lines"] += eff
        per_file.append(
            {
                "file": rel.as_posix(),
                "category": cat,
                "total_lines": total,
                "effective_lines": eff,
            }
        )

    grand_files = sum(b["files"] for b in buckets.values())
    grand_total = sum(b["total_lines"] for b in buckets.values())
    grand_eff = sum(b["effective_lines"] for b in buckets.values())

    if "--json" in sys.argv:
        print(
            json.dumps(
                {
                    "buckets": buckets,
                    "grand_total": {
                        "files": grand_files,
                        "total_lines": grand_total,
                        "effective_lines": grand_eff,
                    },
                    "files": per_file,
                },
                indent=2,
            )
        )
        return 0

    print("MoonBit Effective LOC Summary (non-empty, non-comment):")
    print(f"{'Category':<12} {'Files':>6} {'Total':>8} {'Effective':>10}")
    print("-" * 40)
    for cat in ("core", "tests", "cli", "examples"):
        b = buckets[cat]
        print(f"{cat:<12} {b['files']:>6} {b['total_lines']:>8} {b['effective_lines']:>10}")
    print("-" * 40)
    print(f"{'TOTAL':<12} {grand_files:>6} {grand_total:>8} {grand_eff:>10}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
