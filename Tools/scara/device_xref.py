"""Source-level device cross-reference for DATN PLC sources.

Scope warning: only files that exist as text are scanned. GX-project-only POUs
(e.g. MAIN/MAIN1/POU_01 have no exported source here) are NOT covered, so this
never replaces the GX cross-reference.

Usage:
    python Tools/scara/device_xref.py <root> [--json out.json]
"""

from __future__ import annotations

import argparse
import json
import os
import re
from collections import defaultdict

# Device tokens: D1234, M123, X1A, Y20, W1F, R100, T12, C5.
TOKEN = re.compile(r"\b(D|M|X|Y|W|R|T|C)([0-9A-F]{1,4})\b")

TARGET_RANGES = {
    "D4000-D4023": (("D", 4000, 4023),),
    "D4030-D4036": (("D", 4030, 4036),),
    "M500-M511": (("M", 500, 511),),
    "M120-M123": (("M", 120, 123),),
    "M129-M131": (("M", 129, 131),),
}


def strip_comments(text: str) -> str:
    text = re.sub(r"\(\*.*?\*\)", lambda m: "\n" * m.group(0).count("\n"),
                  text, flags=re.S)
    lines = []
    for line in text.splitlines():
        cut = line.find("//")
        if cut >= 0:
            line = line[:cut]
        lines.append(line)
    return "\n".join(lines)


def scan_file(path: str) -> dict[str, list[int]]:
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        raw = fh.read()
    text = strip_comments(raw)
    found: dict[str, list[int]] = defaultdict(list)
    for lineno, line in enumerate(text.splitlines(), start=1):
        for match in TOKEN.finditer(line):
            found[match.group(0)].append(lineno)
    return found


def in_ranges(token: str, ranges) -> bool:
    kind = token[0]
    try:
        value = int(token[1:], 16 if kind in "XYWR" else 10)
    except ValueError:
        return False
    return any(kind == k and lo <= value <= hi for k, lo, hi in ranges)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("root")
    parser.add_argument("--json")
    args = parser.parse_args()

    files = []
    for base, _dirs, names in os.walk(args.root):
        for name in names:
            if name.lower().endswith((".st", ".csv", ".txt")):
                files.append(os.path.join(base, name))
    files.sort()

    per_device: dict[str, dict[str, list[int]]] = defaultdict(dict)
    for path in files:
        hits = scan_file(path)
        for token, lines in hits.items():
            per_device[token][os.path.relpath(path, args.root)] = lines

    print(f"scanned {len(files)} files under {args.root}")
    for label, ranges in TARGET_RANGES.items():
        print(f"\n## {label}")
        hits = sorted(t for t in per_device if in_ranges(t, ranges))
        if not hits:
            print("  (no source references)")
        for token in hits:
            where = "; ".join(f"{f}:{lines}" for f, lines in per_device[token].items())
            print(f"  {token}: {where}")

    total = sum(len(v) for v in per_device.values())
    print(f"\ntotal distinct device tokens: {len(per_device)}; total refs: {total}")

    if args.json:
        with open(args.json, "w", encoding="utf-8") as fh:
            json.dump({k: v for k, v in sorted(per_device.items())}, fh, indent=1)
        print(f"json: {args.json}")


if __name__ == "__main__":
    main()
