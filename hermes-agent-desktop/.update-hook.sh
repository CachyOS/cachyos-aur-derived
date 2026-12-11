#!/usr/bin/env bash
set -euo pipefail

# The PKGBUILD hardcodes the release tag and the commit it points to, so keep
# both in step with pkgver.
pkgver="$(sed -n 's/^pkgver=//p' PKGBUILD)"
tag="v${pkgver}"
commit="$(git ls-remote https://github.com/NousResearch/hermes-agent.git "refs/tags/${tag}^{}" | cut -f1)"
[[ -n "$commit" ]] || commit="$(git ls-remote https://github.com/NousResearch/hermes-agent.git "refs/tags/${tag}" | cut -f1)"
[[ "$commit" =~ ^[0-9a-f]{40}$ ]] || {
  printf 'error: unable to resolve hermes-agent tag %s: %s\n' "$tag" "$commit" >&2
  exit 1
}

sed -i -e "s/^_pkgver_tag=.*/_pkgver_tag=${tag}/" -e "s/^_commit=.*/_commit=${commit}/" PKGBUILD
