#!/usr/bin/env bash
set -euo pipefail

# Download URLs carry a build id next to the version; read it from the
# updater manifests and make sure both architectures point at the same build.
pkgver="$(sed -n 's/^pkgver=//p' PKGBUILD)"
manifests=https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests
builds=()
for arch in amd64 arm64; do
  info="$(curl -fsSL "${manifests}/linux_${arch}.json")"
  version="$(jq -r .version <<<"$info")"
  build="$(jq -r '.url | split("/")[5]' <<<"$info")"
  build="${build#"${version}-"}"
  [[ "$version" == "$pkgver" && "$build" =~ ^[0-9]+$ ]] || {
    printf 'error: linux_%s manifest reports %s (%s), expected %s\n' "$arch" "$version" "$build" "$pkgver" >&2
    exit 1
  }
  builds+=("$build")
done
[[ "${builds[0]}" == "${builds[1]}" ]] || {
  printf 'error: build ids differ between architectures: %s\n' "${builds[*]}" >&2
  exit 1
}

sed -i "s/^_build=.*/_build=${builds[0]}/" PKGBUILD
