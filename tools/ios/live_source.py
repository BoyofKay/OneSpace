#!/usr/bin/env python3
"""Which app code the live iPhone build uses (release/ios_live_source.json).

  commit          Print the pinned commit.
  check VERSION   Refuse another version, or code that expects a database change
                  Production does not have. The pinned commit must be fetched.

main can already hold an app that needs a newer database, so the live build
never takes its app code from main by itself (D228).
"""
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]


def load() -> dict:
    source = json.loads((ROOT / "release/ios_live_source.json").read_text())
    if not re.fullmatch(r"[0-9a-f]{40}", source["commit"]):
        sys.exit("ios_live_source.json needs the full 40-character commit")
    return source


def problem(source: dict, version: str, schema_files: list[str]) -> str:
    if version != source["version"]:
        return f"The approved app code is {source['version']}, not {version}"
    numbers = [int(found.group(1)) for name in schema_files
               if (found := re.search(r"(?:^|/)(\d{4})_[^/]*\.sql$", name))]
    if not numbers:
        return "The approved commit has no database files to compare"
    known = source["production_migrations_through"]
    if max(numbers) > known:
        return (f"The approved commit contains database change {max(numbers):04d}, "
                f"but Production is recorded up to {known:04d}")
    return ""


def main() -> None:
    source = load()
    if sys.argv[1:] == ["commit"]:
        print(source["commit"])
    elif len(sys.argv) == 3 and sys.argv[1] == "check":
        files = subprocess.run(
            ["git", "ls-tree", "--name-only", source["commit"], "supabase/schema/"],
            cwd=ROOT, check=True, capture_output=True, text=True).stdout.split()
        if found := problem(source, sys.argv[2], files):
            sys.exit(found)
        print(f"Approved app code: {source['version']} at {source['commit']}")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
