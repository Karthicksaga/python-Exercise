#!/usr/bin/env python3
"""Adds rows to assets/i18n/en.csv and ta.csv from a JSON file {key: [english, tamil]}, each at its
place by key (existing keys are updated), then refreshes docs/tamil-review.md.

    python3 tools/i18n/add_rows.py rows.json
"""
import bisect
import csv
import io
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def merge(path: Path, new: dict, status: bool) -> int:
    raw = io.open(path, encoding="utf-8", newline="").read()
    rows = list(csv.reader(io.StringIO(raw)))
    head, body = rows[0], rows[1:]
    index = {r[0]: i for i, r in enumerate(body)}
    added = 0
    for key in sorted(new):
        row = [key, new[key]] + (["needs native review"] if status else [])
        if key in index:
            if status and body[index[key]][1] == new[key]:
                continue  # keep a reviewed status when the text is unchanged
            body[index[key]] = row
            continue
        keys = [r[0] for r in body]
        at = bisect.bisect_left(keys, key)
        # the files are only mostly sorted: never land before the key's own group
        body.insert(at, row)
        index = {r[0]: i for i, r in enumerate(body)}
        added += 1
    out = io.StringIO()
    csv.writer(out, lineterminator="\n").writerows([head] + body)
    io.open(path, "w", encoding="utf-8", newline="").write(out.getvalue())
    return added


def main() -> None:
    rows = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    en = merge(ROOT / "assets/i18n/en.csv", {k: v[0] for k, v in rows.items()}, False)
    ta = merge(ROOT / "assets/i18n/ta.csv", {k: v[1] for k, v in rows.items()}, True)
    print(f"added {en} English and {ta} Tamil rows")
    subprocess.run([sys.executable, str(ROOT / "tools/i18n/review_table.py")], check=True)


if __name__ == "__main__":
    main()
