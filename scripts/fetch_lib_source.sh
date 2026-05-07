#!/usr/bin/env bash
# fetch_lib_source.sh — vendor the LangChain.ex hex package source for the auditor's grep verifier.
#
# Pinned version is in lib_source/VERSION. Bumping it changes the auditor's ground truth —
# you should bump auditor.SCHEMA_VERSION in scripts/benchmark/auditor.py and re-run audits.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

VERSION_FILE="lib_source/VERSION"
DEFAULT_VERSION="0.3.3"

VERSION="${1:-}"
if [[ -z "${VERSION}" ]]; then
  if [[ -f "${VERSION_FILE}" ]]; then
    VERSION="$(cat "${VERSION_FILE}")"
  else
    VERSION="${DEFAULT_VERSION}"
  fi
fi

mkdir -p lib_source
echo "${VERSION}" > "${VERSION_FILE}"

TARGET_DIR="lib_source/langchain-${VERSION}"
if [[ -d "${TARGET_DIR}" && -d "${TARGET_DIR}/lib" ]]; then
  echo "[fetch_lib_source] ${TARGET_DIR} already populated, skipping."
  exit 0
fi

TMPDIR="$(mktemp -d)"
trap 'rm -rf "${TMPDIR}"' EXIT

URL="https://repo.hex.pm/tarballs/langchain-${VERSION}.tar"
echo "[fetch_lib_source] downloading ${URL}"
if command -v curl >/dev/null 2>&1; then
  curl -fsSL -o "${TMPDIR}/langchain.tar" "${URL}"
elif command -v wget >/dev/null 2>&1; then
  wget -q -O "${TMPDIR}/langchain.tar" "${URL}"
else
  echo "need curl or wget" >&2
  exit 2
fi

# Hex tarballs are a tar containing a `contents.tar.gz` we need to extract.
mkdir -p "${TMPDIR}/outer"
tar -xf "${TMPDIR}/langchain.tar" -C "${TMPDIR}/outer"

if [[ ! -f "${TMPDIR}/outer/contents.tar.gz" ]]; then
  echo "[fetch_lib_source] unexpected tarball layout — no contents.tar.gz found" >&2
  ls -la "${TMPDIR}/outer" >&2
  exit 3
fi

mkdir -p "${TARGET_DIR}"
tar -xzf "${TMPDIR}/outer/contents.tar.gz" -C "${TARGET_DIR}"

# Keep only lib/ and mix.exs for the auditor — drop test/, .gitignore, etc.
find "${TARGET_DIR}" -mindepth 1 -maxdepth 1 ! -name 'lib' ! -name 'mix.exs' ! -name 'README.md' ! -name 'LICENSE' -exec rm -rf {} +

echo "[fetch_lib_source] vendored to ${TARGET_DIR}"
echo "[fetch_lib_source] symbols available:"
grep -rE "^\s*def [a-z_]+!?(/[0-9]+)?" "${TARGET_DIR}/lib" | head -10 || true
