#!/usr/bin/env python3
"""fetch_lib_source.py -- vendor the LangChain.ex hex package source.

Cross-platform Python replacement for fetch_lib_source.sh.

Usage:
    python scripts/fetch_lib_source.py [version]

If version is omitted, reads from lib_source/VERSION (default 0.3.3).
"""
from __future__ import annotations

import io
import re
import shutil
import sys
import tarfile
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_VERSION = "0.3.3"
KEEP_NAMES = {"lib", "mix.exs", "README.md", "LICENSE"}


def fetch(version: str | None = None) -> None:
    version_file = REPO_ROOT / "lib_source" / "VERSION"

    if not version:
        if version_file.exists():
            version = version_file.read_text().strip()
        else:
            version = DEFAULT_VERSION

    lib_source_dir = REPO_ROOT / "lib_source"
    lib_source_dir.mkdir(parents=True, exist_ok=True)
    version_file.write_text(version + "\n")

    target_dir = lib_source_dir / f"langchain-{version}"
    if target_dir.is_dir() and (target_dir / "lib").is_dir():
        print(f"[fetch_lib_source] {target_dir} already populated, skipping.")
        return

    url = f"https://repo.hex.pm/tarballs/langchain-{version}.tar"
    print(f"[fetch_lib_source] downloading {url}")

    with urllib.request.urlopen(url) as resp:
        outer_bytes = resp.read()

    # Hex tarballs are a tar containing contents.tar.gz
    outer_tar = tarfile.open(fileobj=io.BytesIO(outer_bytes), mode="r:")
    contents_member = None
    for member in outer_tar.getmembers():
        if member.name == "contents.tar.gz":
            contents_member = member
            break
    if contents_member is None:
        print(
            "[fetch_lib_source] unexpected tarball layout -- no contents.tar.gz found",
            file=sys.stderr,
        )
        outer_tar.close()
        sys.exit(3)

    contents_file = outer_tar.extractfile(contents_member)
    if contents_file is None:
        print("[fetch_lib_source] could not read contents.tar.gz", file=sys.stderr)
        outer_tar.close()
        sys.exit(3)
    contents_bytes = contents_file.read()
    outer_tar.close()

    # Extract contents.tar.gz to target_dir
    target_dir.mkdir(parents=True, exist_ok=True)
    inner_tar = tarfile.open(fileobj=io.BytesIO(contents_bytes), mode="r:gz")
    inner_tar.extractall(path=target_dir)  # noqa: S202
    inner_tar.close()

    # Keep only lib/, mix.exs, README.md, LICENSE -- remove everything else
    for child in list(target_dir.iterdir()):
        if child.name not in KEEP_NAMES:
            if child.is_dir():
                shutil.rmtree(child)
            else:
                child.unlink()

    print(f"[fetch_lib_source] vendored to {target_dir}")

    # Report extracted symbols
    print("[fetch_lib_source] symbols available:")
    lib_dir = target_dir / "lib"
    if lib_dir.exists():
        pattern = re.compile(r"^\s*def [a-z_]+!?(/[0-9]+)?")
        count = 0
        for ex_file in sorted(lib_dir.rglob("*.ex")):
            try:
                for raw_line in ex_file.read_text(
                    encoding="utf-8", errors="replace"
                ).splitlines():
                    if pattern.match(raw_line):
                        print(
                            f"  {ex_file.relative_to(target_dir)}: {raw_line.strip()}"
                        )
                        count += 1
                        if count >= 10:
                            return
            except OSError:
                continue


def main() -> int:
    version = sys.argv[1] if len(sys.argv) > 1 else None
    try:
        fetch(version)
    except Exception as e:
        print(f"[fetch_lib_source] error: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
