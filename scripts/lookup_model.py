#!/usr/bin/env python3
"""lookup_model.py — find a model slug in config files and print its metadata.

Usage: python scripts/lookup_model.py <slug>
Output: <config_file>|<runner_type>|<provider>
Exit 0 if found, 1 if not found.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
CONFIG_FILES = [
    REPO_ROOT / "config" / "models.json",
    REPO_ROOT / "config" / "claude_code_models.json",
]


def main() -> int:
    if len(sys.argv) < 2:
        print("Usage: python scripts/lookup_model.py <slug>", file=sys.stderr)
        return 2

    slug = sys.argv[1]

    for cfg_path in CONFIG_FILES:
        if not cfg_path.exists():
            continue
        data = json.loads(cfg_path.read_text(encoding="utf-8"))
        for model in data.get("models", []):
            if model.get("slug") == slug:
                runner_type = model.get("runner_type", "opencode")
                provider = model.get("provider", "")
                # Print relative path for cleaner output
                try:
                    rel = cfg_path.relative_to(REPO_ROOT)
                except ValueError:
                    rel = cfg_path
                print(f"{rel}|{runner_type}|{provider}")
                return 0

    print(f"Model '{slug}' not found", file=sys.stderr)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
