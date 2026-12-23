#!/usr/bin/env bash
set -euo pipefail

# The UI pins the libpearl release it builds against; bundle the same one.
pkgver="$(sed -n 's/^pkgver=//p' PKGBUILD)"
libpearl="$(curl -fsSL "https://raw.githubusercontent.com/Seafoam-Labs/Shelly-ALPM/v${pkgver}/Shelly.Ui.Gtk/build.zig.zon" |
  sed -n 's|.*/libpearl/archive/refs/tags/v\([^"]*\)\.tar\.gz".*|\1|p')"
[[ "$libpearl" =~ ^[0-9]+(\.[0-9]+)+$ ]] || {
  printf 'error: no libpearl version found for shelly %s\n' "$pkgver" >&2
  exit 1
}

sed -i "s/^_libpearl_ver=.*/_libpearl_ver=${libpearl}/" PKGBUILD
