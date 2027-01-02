#!/usr/bin/env bash
set -euo pipefail

# The upstream release is tagged <pkgver>-<upstream pkgrel>; pick the newest
# upstream pkgrel for this pkgver and store it in _upstream_pkgrel.
pkgver="$(sed -n 's/^pkgver=//p' PKGBUILD)"
auth=()
[[ -n "${GH_TOKEN:-}" ]] && auth=(-H "Authorization: Bearer ${GH_TOKEN}")
rel="$(curl -fsSL "${auth[@]}" \
  'https://api.github.com/repos/ungoogled-software/ungoogled-chromium-archlinux/releases?per_page=30' \
  | jq -r --arg v "$pkgver" '[.[] | select(.draft | not) | .tag_name
      | select(startswith($v + "-")) | ltrimstr($v + "-") | tonumber] | max // empty')"
[[ "$rel" =~ ^[0-9]+$ ]] || {
  printf 'error: no ungoogled-chromium-archlinux release found for %s\n' "$pkgver" >&2
  exit 1
}

sed -i "s/^_upstream_pkgrel=.*/_upstream_pkgrel=${rel}/" PKGBUILD
