# Building it

An x86-64 Docker host cross-compiles the release. The compile takes roughly half an hour with 4 jobs and about 16 GB of memory available to Docker.

## Inputs

The build volume, mounted at `/work`, needs two things the scripts do not download:

- `/work/android-ndk-r27d`: Android NDK r27d for Linux.
- `/work/termux-openssl`: `include/` and `lib/` from the 32-bit Termux `openssl` package. The release used the headers and libraries of OpenSSL 3.6.5. The binary links `libssl.so.3` and `libcrypto.so.3` dynamically.

[`build/Dockerfile`](build/Dockerfile) provides Rust 1.100.0 and the host tools. Its base image, Debian packages and rustup installer are not pinned.

## Steps

Run from the repository root. `fetch.sh` clones the upstream tag, applies [`patches/`](patches/) (04 and 05 modify dependency sources inside the isolated Cargo home) and fetches crates. `build.sh` compiles and strips the binary. `package.py` writes the `.deb`, the tarball and their checksums to `out/`.

```sh
docker build -t codex-armv7-build build
docker run --rm -v "$PWD:/in:ro" -v "$PWD/out:/out" -v codex-armv7-work:/work codex-armv7-build sh /in/build/fetch.sh
docker run --rm -v "$PWD:/in:ro" -v "$PWD/out:/out" -v codex-armv7-work:/work codex-armv7-build sh /in/build/build.sh
docker run --rm -v "$PWD:/in:ro" -v "$PWD/out:/out" -v codex-armv7-work:/work codex-armv7-build python /in/build/package.py
```

[`Cargo.lock`](Cargo.lock) records the dependency selection of the released binary.

## What this does not establish

The release was built from a prepared volume and a fresh upstream clone and Cargo home. Nobody has yet reproduced it on a second machine, and identical output is not claimed.
