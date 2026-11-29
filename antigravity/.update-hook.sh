#!/usr/bin/env bash
set -euo pipefail

# Download URLs carry a build (execution) id next to the version; the hub
# updater's /releases endpoint maps every released version to its id.
pkgver="$(sed -n 's/^pkgver=//p' PKGBUILD)"
build="$(curl -fsSL https://antigravity-hub-auto-updater-974169037036.us-central1.run.app/releases |
  jq -r --arg v "$pkgver" '[.[] | select(.version == $v) | .execution_id] | first // empty')"
[[ "$build" =~ ^[0-9]+$ ]] || {
  printf 'error: no antigravity build id found for %s\n' "$pkgver" >&2
  exit 1
}

sed -i "s/^_build=.*/_build=${build}/" PKGBUILD
