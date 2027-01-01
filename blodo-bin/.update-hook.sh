#!/usr/bin/env bash
set -euo pipefail

# nvchecker reports the GitHub tag verbatim (e.g. v0.4.0) while pkgver must
# carry no leading v, and the pinned AppImage hashes belong to the new
# release, so normalize the version and refresh hashes/.SRCINFO from the
# release's SHA256SUMS.txt after an auto-bump.
pkgver=$(sed -n 's/^pkgver=//p' PKGBUILD)
pkgver=${pkgver#v}
sed -i "s/^pkgver=.*/pkgver=${pkgver}/" PKGBUILD

sums=$(curl -fsSL "https://github.com/sogik/blodo/releases/download/v${pkgver}/SHA256SUMS.txt")
for arch in x86_64 aarch64; do
  h=$(printf '%s\n' "$sums" | grep -E "Blodo-${arch}\.AppImage$" | awk '{print $1}')
  sed -i "s|^sha256sums_${arch}=.*|sha256sums_${arch}=('${h}')|" PKGBUILD
  sed -i "s|^\tsha256sums_${arch} = .*|\tsha256sums_${arch} = ${h}|" .SRCINFO
  sed -i "s|blodo-bin-[0-9.]*-${arch}|blodo-bin-${pkgver}-${arch}|" .SRCINFO
  sed -i "s|releases/download/v[0-9.]*/|releases/download/v${pkgver}/|" .SRCINFO
done
sed -i "s|^\tpkgver = .*|\tpkgver = ${pkgver}|" .SRCINFO