#!/usr/bin/env bash
set -euo pipefail

pkgver="$(sed -n 's/^pkgver=//p' PKGBUILD)"
auth=()
[[ -n "${GH_TOKEN:-}" ]] && auth=(-H "Authorization: Bearer ${GH_TOKEN}")
build="$(curl -fsSL "${auth[@]}" \
  "https://api.github.com/repos/nodecode-ai/nodecode/releases/tags/v${pkgver}" \
  | jq -r '.assets[].name | select(endswith("-x86_64-linux.tar.gz")) | ltrimstr("nodecode-") | rtrimstr("-x86_64-linux.tar.gz")' \
  | head -n1)"
[[ "$build" =~ ^[0-9a-f]{7,40}$ ]] || {
  printf 'error: no x86_64-linux release asset found for v%s\n' "$pkgver" >&2
  exit 1
}

sed -i "s/^_build=.*/_build=${build}/" PKGBUILD
