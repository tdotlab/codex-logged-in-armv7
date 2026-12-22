# Bootstrap recipe: handoff notes

How the Termux bootstrap used by Tenrex (and a sister app built the same way) is produced here, what
is known to be wrong with the current one, and how to rebuild it. This is operational
documentation for whoever picks the work up; BUILD.md covers the Codex build. Claims name the
run or commit they come from. Nothing here has been run on a phone unless it says so.

## What it is for

A Termux fork with its own package id needs a bootstrap (the base `$PREFIX`: bash, apt,
dpkg, coreutils, and so on) whose paths say `/data/data/<pkg>` instead of
`/data/data/com.termux`. `bootstrap/bootstrap.sh` builds one entirely from source with
Termux's own `termux-packages` tooling, plus `openssl ca-certificates git ripgrep proot-distro
openssh python`.
Consumers: `tdotlab/tenrex` (app `com.tenrex`) and a second Termux-fork app under a different package id. They do not rebuild it: they download the release assets and, when the
package differs, byte-rewrite them with `rename-bootstrap.py` (same-length names only).

## Current state (2026-12-20)

The working bootstrap is the prerelease `ci-bootstrap-f1cec3c` (commit `f1cec3c`), built for
`PKG=com.cdxlab` from `termux-packages` `b86aa10b215a5dc64ccbe869704d9c371d756958`
(2026-11-28). The recipe default has since moved to `com.tenrex` (commit `2de9872`), so
**no bootstrap built natively for `com.tenrex` exists yet**; the Tenrex APK renames the
`com.cdxlab` one in CI. Everything is on `main` as of 2026-12-20: the CI workflows, patches
11-14 and these docs. Pushes that touch `bootstrap/**` or the workflow files start the
chained build (73 minutes on 2026-12-04), and pushes touching `patches/**` or `build/**` start the Codex
armv7 build, so put `[skip ci]` in the message of any push that should not build.

The two faults below are fixed in the recipe (2026-12-21), with `tests/test_bootstrap.py` holding
them fixed. `ci-bootstrap-f1cec3c` predates that and still has them.

## How a build runs

`.github/workflows/termux-bootstrap.yml` runs `bootstrap-stage.yml` three times in a chain
(stage1, stage2, stage3), for `arm` and `aarch64` in parallel. The whole build of
`f1cec3c` finished in the first stage, 73 minutes. The chain is there because a GitHub job is
capped at 6 h: `bootstrap/stage.sh` runs `bootstrap.sh` inside Termux's
`ghcr.io/termux/package-builder` container with `timeout` of 290 minutes. If time runs out
it tars the container's state (`/data/data` with the built-package markers, and
`termux-packages/output`) into `state-<arch>.tar`, uploaded as an artifact with 3 days of
retention; the next stage restores it and `build-package.sh` skips what is marked built.
When `bootstrap-<arch>.zip` exists, later stages see the artifact and do nothing. The final
`release` job publishes both zips as prerelease `ci-bootstrap-<sha7>`. If GitHub refuses
(403) to tag the commit, it falls back to tagging the default branch; the title and notes
still name the commit built.

`bootstrap.sh` makes these edits to the fetched `termux-packages` tree, each guarded and
re-runnable: it sets `TERMUX_APP__PACKAGE_NAME` in `scripts/properties.sh`; replaces the
`fuse-overlayfs` NDK overlay with a plain copy (needs no `/dev/fuse` or capabilities);
swaps the stale `bzip2` package name for `libbz2`; downloads nano from `ftp.gnu.org`
(`nano-editor.org` times out from runners); exports the app paths in `termux-tools`'
`termux_step_pre_configure`, because its configure otherwise assumes `com.termux`; and changes
`build-bootstraps.sh` to unpack only what was asked for and its dependencies
(`scripts/cdxlab-closure.py`, written by the script) and to tell the second stage its package
manager and architecture. It fails if a dependency is missing.
`stage.sh` retries `bootstrap.sh` up to three times within a stage (flaky source downloads,
Maven Central 429s during apt's Gradle step).

Rebuild: Actions > "Termux bootstrap" > Run workflow, or push a change under `bootstrap/`.
Budget a bit over an hour per architecture, no inputs needed. After it
publishes, check the zip: `unzip` it and `grep -rl --binary-files=text /data/data/com.termux`.
Expected leftovers are comments, examples and documentation in `termux-exec` and
`proot-distro`, and one error message in `proot`. A successful exit code alone did not catch
the `termux-tools` problem.

Do not change `bootstrap/**` or the workflow files casually: any push under those paths
starts that build (use `[skip ci]` for non-functional edits). `docs/**` and `*.md` do
not trigger it.

## Faults in `ci-bootstrap-f1cec3c`, fixed in the recipe

`tdotlab/tenrex` works around both (`fix-bootstrap.py` at build time, `fix-prefix.sh` for
installed prefixes); a bootstrap built from the recipe as it is now needs neither.

1. `dpkg-perl` was installed and Depends on `clang`, which was not, so apt refused every install
   with "Unmet dependencies". Cause: `build-bootstraps.sh` unpacks every non-static `.deb` in
   `output/`, build dependencies included. 175 packages came out where 96 were asked for or
   needed (arm: 416 MB installed instead of 148 MB, by the packages' own figures): git's GUI and
   SVN sides, Tk, X11, Doxygen, DocBook, SWIG, Subversion, Tor. Now only the dependency closure
   goes in, as in Termux's own bootstraps. What is gone is in the repository: `pkg install`.
2. The second stage had `TERMUX_PACKAGE_MANAGER=""` and `TERMUX_PACKAGE_ARCH=""`, so no package
   postinst ran on first launch, and line 290 of the script printed `[: =: unary operator
   expected`. Cause: `build-bootstraps.sh` never sets the first, and passes the second from
   `$package_arch`, which is local to another of its functions. (`termux-tools`' configure,
   suspected earlier, has nothing to do with it.) `stage.sh` now fails if either is empty.

## OpenSSL and Codex

The bootstrap has OpenSSL 3 (`libssl.so.3`). Termux's `codex` 0.179.0 needs `libssl.so.4`
and does not start on it, which is why the Tenrex arm64 build pins Codex 0.174.0 to an old CI
artifact. OpenSSH has the same trouble: the one in Termux's repository links OpenSSL 4
since December 2026, so `openssh` is now built into the bootstrap. A rebuild against a newer `termux-packages` ref would pick up OpenSSL 4; bump
`TERMUX_PACKAGES_REF` deliberately and re-check the `termux-tools` edit still applies (the
script exits with "overlay block not found; upstream changed ..." when the toolchain script
moved).

## Checklist for the next bootstrap rebuild

1. Decide the package: `PKG=com.tenrex` is the default now. A package that is not exactly
   10 characters cannot be used with `rename-bootstrap.py`.
2. Pick `TERMUX_PACKAGES_REF` (commit), edit the workflow's `env`, push without `[skip ci]`.
3. Run `python3 -m unittest discover -s tests`: it applies every edit to that ref and assembles
   a bootstrap from stand-in packages.
4. After it publishes, run the `com.termux` grep, then emulate first launch (Termux's
   `termux-docker` image under `qemu-user-static`, see Tenrex's `docs/GOTCHAS.md`) before any
   phone.
5. Point consumers at the new tag: `BOOTSTRAP_TAG` and `BOOTSTRAP_PKG` in Tenrex
   `ci/apk.env`, and the same variables (plus `BOOTSTRAP_SHA256`, a pin on the arm64 zip) in the
   other consumer's env files.
   Empty `DROP_PACKAGES` there; `fix-bootstrap.py` then changes nothing.
