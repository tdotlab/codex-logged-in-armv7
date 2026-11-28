# Codex on 32-bit Termux

An experimental build of the open-source [OpenAI Codex CLI](https://github.com/openai/codex) for 32-bit ARM Android. This repository records a successful build and the modifications needed to investigate and reproduce it. It is not an official OpenAI or Termux package.

On an Android 11 ARMv7 Termux phone, the compiled CLI started, used an existing ChatGPT login, and returned a real model response. The interactive interface also opened and the owner reported a successful response. This is evidence for that device and source revision; a clean independent rebuild has not yet been completed.

## Important limitations

- Android sandbox enforcement and command execution have not been verified. Do not assume desktop sandbox protections apply.
- The mxc SDK patch skips policy-hash logging on Android, and the pagable patch accepts a different 32-bit structure size. Both need runtime and safety review.
- The separate code-mode host executable is missing; the tested CLI reported that code mode fails closed.
- The binary reports `codex-cli 0.0.0`, because it is a source build. The default daemon startup could not find a complete local package; interactive startup worked with `--no-daemon`.
- The model picker displayed one Luna version and the session displayed another. The cause has not been investigated.

## Build record

Upstream Codex revision: [`8cae463a69aced7705440acaaa9c9cba2d36e056`](https://github.com/openai/codex/tree/8cae463a69aced7705440acaaa9c9cba2d36e056). Rust `1.100.0` (`0ef1bc386`), NDK `r27d`, Rust target `armv7-linux-androideabi`, Android API 24. The cross-build ran in an x86-64 Linux container using one Cargo job and the target phone's Termux OpenSSL 3.6.5 headers and shared libraries. The resulting ELF was 32-bit ARM and used Android's `/system/bin/linker`.

[`Cargo.lock`](Cargo.lock) preserves the experiment's exact dependency selections; SHA-256: `e4d6899b88e0c2abfc141862851f835fd48e4ea1b951fb69e42440cc836f3cb5`. [`patches/`](patches/) contains the five recorded changes. [`build/build.sh`](build/build.sh) is the actual build command and environment, not a standalone installer. [`build/Dockerfile`](build/Dockerfile) records the container recipe; its Debian packages and rustup installer were not pinned. See [BUILD.md](BUILD.md) for patch locations and details.

The original stripped test binary had SHA-256 `bcfb9d1065bc4d88ead67840ade9f4563c25cfddade60fd42e27c8d9ffaf37bb`. Build outputs, target libraries, caches, and credentials are not distributed here.

## License and attribution

Codex is Apache-2.0 licensed. This project contains patches against Codex, Microsoft's mxc SDK and the Apache-2.0 `pagable` crate. See [LICENSE](LICENSE), upstream [NOTICE](NOTICE), and [BUILD.md](BUILD.md) for source revisions and attribution. Check dependency licenses and notices before distributing a compiled binary.
