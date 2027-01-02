# Contributing to CachyOS/cachyos-aur-derived

This repository maintains package recipes derived from the Arch User Repository
(AUR). Follow the [Arch packaging guidelines][arch]. Write package descriptions,
issues and pull requests in English.

## Report a problem or propose a change

Search open and closed issues and pull requests first. Check upstream and the
AUR for an existing fix. Respect decisions on previously declined proposals.

- **Bug reports** should include the package version, repository revision,
  relevant environment, expected behavior and actual result. Share the smallest
  tested command, input or configuration that reproduces the problem. Remove
  credentials and personal details. If another attempt risks harm, share the
  original evidence and explain why you stopped.
- **Feature requests** should describe the task, current workaround and one
  verifiable outcome. Discuss broad changes and new dependencies with maintainers
  first. For niche setups, show the impact and confirm maintainer interest.
- **Package requests** should link the AUR entry and upstream release, explain
  the chosen variant and identify any missing build or runtime dependencies.
  Check Arch, CachyOS and this tree for existing packages and providers.
  Verify that the license permits redistribution of the built package.

## Choose the files to change

`ci/list-packages.sh` discovers `*/PKGBUILD` at the repository root. Match the
directory name, `pkgbase` in `.SRCINFO` and the [nvchecker table name][pkgctl].
For a single package, `pkgbase` defaults to `pkgname`. Split packages share one
`pkgbase` with a `pkgname` array and a `package_<name>()` function per output.

| Task | Expected changes |
| --- | --- |
| Import a package from the AUR | Follow the [import steps](#import-a-package-from-the-aur). Preserve the AUR release number for an unchanged first import. |
| Write a new recipe | Include `PKGBUILD`, `.SRCINFO`, `.nvchecker.toml` and all referenced local files in `<pkgbase>/`. |
| Update upstream version | Set `pkgver`, reset `pkgrel=1`, check sources and checksums, regenerate `.SRCINFO`. |
| Rebuild the same version | Increment `pkgrel` when the package changes or needs rebuilding. Regenerate `.SRCINFO`. |
| Fix version tracking only | Edit `.nvchecker.toml`. Leave `pkgver`, `pkgrel` and `.SRCINFO` alone. |

## Import a package from the AUR

1. Identify the AUR `pkgbase` and record the AUR commit in the PR description.
   Compare the recipe with the upstream release. Review all scripts and patches
   before running package tools.
2. Copy the reviewed `PKGBUILD` and its required local files into `<pkgbase>/`.
   Include patches, install scripts, launchers, service files and keys as needed.
   Preserve attribution. Leave out AUR Git metadata and build artifacts.
3. Keep the AUR `epoch`, `pkgver` and `pkgrel` on an unchanged first import.
   Explain any CachyOS adjustments. If they change the built package at the
   same version, bump `pkgrel`. For later syncs, preserve local patches and
   check version ordering against the published package with `vercmp`.
4. Configure [automatic updates](#keep-automatic-updates-working) in
   `.nvchecker.toml`. Generate `.SRCINFO` from the final local recipe and
   [verify the result](#verify-your-changes), including every split package.

### Review proprietary packages

For proprietary software, including `-bin` variants, reviewers may ask whether
CachyOS can redistribute the packaged binary through its mirrors. When adding
a package or reviewing changed terms, consider including these details in the PR.

- Link the upstream license or EULA for the exact release and artifact.
- Identify the relevant clause or separate permission. Note restrictions on
  repackaging, modification or mirroring, along with any required notices.
- Name the license file and verify its installed path under
  `/usr/share/licenses/$pkgname/`. Flag any missing license or required notice.

An [AUR entry][aur-repo] alone does not establish permission to redistribute
the binary. If permission is unclear, keep the patch in draft and describe the
open question. If the terms prohibit redistribution, do not publish the binary.
The [CachyOS repository policy][policy] separately covers use of the repository
in other distributions.

## Write the PKGBUILD

Follow [CachyOS AUR safety guidance][aur]. Inspect the full `PKGBUILD`, install
scripts, patches, hooks and nvchecker configuration before running package tools.
Even `makepkg --printsrcinfo` executes top-level shell code.

- Compare AUR changes with upstream and the local recipe. Preserve CachyOS
  patches, attribution and local formatting. Comment only on non-obvious constraints.
- Follow `/usr/share/pacman/PKGBUILD.proto` and [PKGBUILD(5)][pkgbuild] for new
  recipes. Omit unused fields. Keep [AUR variant names][naming]. Reserve `-git`
  for moving revisions. Prebuilt variants of source packages usually use `-bin`.
- Write a short English `pkgdesc`. Set `url` to the project site and use SPDX
  identifiers in `license`. Install required license texts under
  `/usr/share/licenses/$pkgname/`.
- Keep release `pkgver` and `pkgrel` assignments literal and left-aligned so the
  updater can read them. Prefix private variables with `_`. Preserve `epoch`.
  Check version ordering with `vercmp` before considering an epoch increase.
- Use `arch=('any')` only for architecture-independent contents. For native
  builds, support `x86_64` and let the [CachyOS build environment][build] select
  CPU and LTO flags. Explain any necessary overrides.
- Put runtime requirements in `depends`, build-only tools in `makedepends`, test
  requirements in `checkdepends` and optional features in `optdepends` with a reason.
  Assume `base-devel` is installed. Use `conflicts` for mutually exclusive variants
  and versioned `provides` where appropriate. Reserve `replaces` for migrations.
- Pin release sources to upstream archives, tags or commits. Match each source
  array to its checksums in order, including architecture-specific arrays.
  Review URLs and `validpgpkeys` before running `updpkgsums`. Verify upstream
  hashes or signatures where available. Investigate mismatches before changing
  a checksum. Never bypass a failed check with `SKIP` or disable signature checks.
- Patch in `prepare()`, compile in `build()`, test in `check()` and install into
  `"$pkgdir"` in `package()`. Quote paths. Never use `sudo`, start services or
  write to the live system from a recipe.

### VCS checksums

Follow the [Arch VCS guidelines][vcs] when an AUR recipe uses `SKIP`.

- For a moving branch or VCS head, use `SKIP` for that source. Keep checksums
  for fixed files in the same array, including local patches.
- For a stable Git tag or pinned commit, prefer a checksum generated by
  `makepkg -g` or `updpkgsums`. If you retain an inherited `SKIP`, explain why.
  A release archive is a fixed file even when its URL contains a Git tag.
- Explain new uses of `SKIP` in the PR. The bot's `ci/render-pr-body.sh`
  flags added lines containing `SKIP` in the `PKGBUILD` diff for manual review.

## Keep automatic updates working

Match the [nvchecker source][nvchecker] to the release channel used by
`PKGBUILD`. The result must match `pkgver` without `epoch` or `pkgrel`.
For a project that tags releases as `v1.2.3`, this template returns `1.2.3`.
Replace `example-tool` with the package base and use the upstream Git URL.

```toml
[example-tool]
source = "git"
git = "https://example.org/upstream/example-tool.git"
prefix = "v"
```

- Omit `prefix` for tags like `1.2.3`. Test filters against a real release and
  a tag that should be excluded. Quote table names containing dots or plus signs,
  for example `["example.tool"]`.
- For PyPI, use the upstream project name. For AUR tracking, set
  `strip_release = true` and handle any epoch separately.
- `ci/update-one.sh` **modifies files**. Test it in a disposable checkout.
  It normally runs `pkgctl version upgrade` and regenerates `.SRCINFO`.
  With `.update-hook.sh`, it defers checksum updates, runs the hook in the
  package directory, then runs `updpkgsums` and regenerates `.SRCINFO`.
  Use a hook only for values the version cannot supply, such as a build ID.
  Validate the value against the selected release and exit nonzero on failure.
- Reuse `ci/sync-from-aur.sh` for individual AUR variables when necessary.
  It checks that versions match. These updates require manual review.
  The bot stages only `PKGBUILD` and `.SRCINFO`.

## Build environment

On an up-to-date Arch Linux or CachyOS build host, install the standard tools
from the distribution repositories.

```sh
sudo pacman -S --needed base-devel devtools pacman-contrib nvchecker namcap
```

[devtools][devtools] provides `pkgctl`, `mkarchroot` and `makechrootpkg`.
`pacman-contrib` provides `updpkgsums`. Install `git` for Git sources and
`jq` for `ci/check-updates.sh`. The [nvchecker package][nvdeps] uses
`python-jq` for the `jq` source and `python-packaging` for PyPI.

## Verify your changes

Run the checks that apply to the change. Match the environment and flags in
`.github/workflows/aur-update.yml` and `ci/` for the steps they cover. Run
`makepkg` as an unprivileged user.

Report a check as **unavailable** if the environment prevents it from running.
Examples include a missing tool, blocked network access, insufficient permissions
or a missing build chroot. Give the command and the specific blocker. A checksum
mismatch, failed test or build error counts as a **failure**. Record intentionally
skipped checks separately and continue with the remaining checks.

**Keep `ci/open-update-prs.sh` out of local tests.** This publication script runs
`git reset --hard`, pushes branches to `origin` and can close or merge PRs.

### Recipes and metadata

From the package directory, run `bash -n PKGBUILD` and check each changed
shell script separately with `bash -n`. Generate new or changed metadata with
`makepkg --printsrcinfo > .SRCINFO`. To check the existing file without writing
to it, run `makepkg --printsrcinfo | diff -u .SRCINFO -`. Never hand-edit `.SRCINFO`.

### Version tracking

From the repository root, set `pkgbase` to the directory name and run
`pkgctl version check --json --verbose "$pkgbase"`. This contacts upstream.
Check that the result matches the intended release and inspect the status.
[Exit code 2][check] means an update exists. Code 3 means a check failed.

### Sources and builds

For changed sources, run `makepkg --verifysource` in the package directory.
It may download files. The update workflow runs it only with `VERIFY_SOURCE=true`.

For build or packaging changes, build in a clean chroot with the target
repositories. Run `namcap` on the recipe and built packages. Test installation,
upgrades and service behavior in a disposable environment when relevant.

For fixes, run the same reproducer on the base and patched revisions and
check a nearby unaffected case. Add a regression test where practical.

## Prepare a pull request

Keep each PR focused on one change. The bot uses `<pkgbase>: update to <pkgver>`
for version updates. Review the full diff against the target branch, run
`git diff --check` and inspect `git status --short`. Exclude downloads,
build outputs and `.ci/` reports.

- Explain the problem, the fix and any intentional differences from the AUR.
  Include the old and new versions for updates.
- For a fix, include the tested reproducer and results before and after the
  change. Link the regression test if available.
- List the commands you ran, outcomes, test counts where applicable and gaps.
  Report source verification, build success and runtime testing separately.
- Repeat the relevant checks after the final edit. Keep the PR in draft if a
  required check failed, was skipped or could not run. Explain the blocker.

[arch]: https://wiki.archlinux.org/title/Arch_package_guidelines
[aur]: https://wiki.cachyos.org/cachyos_basic/faq/#aur-safety-practices
[aur-repo]: https://wiki.archlinux.org/title/Arch_User_Repository
[vcs]: https://wiki.archlinux.org/title/VCS_package_guidelines
[devtools]: https://archlinux.org/packages/extra/any/devtools/files/
[nvdeps]: https://archlinux.org/packages/extra/any/nvchecker/
[policy]: https://wiki.cachyos.org/policy/repository_policy/
[naming]: https://wiki.archlinux.org/title/AUR_submission_guidelines
[build]: https://wiki.cachyos.org/configuration/development/
[pkgbuild]: https://man.archlinux.org/man/PKGBUILD.5.en
[pkgctl]: https://man.archlinux.org/man/pkgctl-version.1.en
[nvchecker]: https://man.archlinux.org/man/nvchecker.1.en
[check]: https://man.archlinux.org/man/pkgctl-version-check.1.en
