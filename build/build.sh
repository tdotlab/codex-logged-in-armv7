#!/bin/sh
# Release cross-build of the prepared tree. Run fetch.sh first.
set -eu
R=/work/release
. /in/build/openssl.env
N=/work/android-ndk-r27d
L="$N/toolchains/llvm/prebuilt/linux-x86_64/bin"
T=armv7-linux-androideabi
export CARGO_HOME=$R/cargo RUSTUP_TOOLCHAIN=1.100.0 CARGO_TARGET_DIR=$R/target
export CARGO_PROFILE_RELEASE_DEBUG=0 CARGO_INCREMENTAL=0
export CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_LINKER="$L/armv7a-linux-androideabi24-clang"
# Termux's libraries are here; RUNPATH means no wrapper script is needed.
export CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_RUSTFLAGS="-C link-arg=-Wl,--enable-new-dtags,-rpath=/data/data/com.termux/files/usr/lib"
export CC_armv7_linux_androideabi="$L/armv7a-linux-androideabi24-clang"
export CXX_armv7_linux_androideabi="$L/armv7a-linux-androideabi24-clang++"
export AR_armv7_linux_androideabi="$L/llvm-ar"
export ANDROID_NDK_HOME="$N" ANDROID_NDK_ROOT="$N"
export CMAKE_BUILD_PARALLEL_LEVEL=4
JOBS=${JOBS:-4}

# OpenSSL goes into the binary. Linked to Termux's libssl.so.3, Codex stopped starting when
# Termux moved to OpenSSL 4 (December 2026) and an upgrade removed that library.
# openssldir is Termux's own, so the certificates and openssl.cnf stay the ones it manages.
O=$R/openssl-$OPENSSL_VERSION
if [ ! -f "$O/done" ]; then
    rm -rf "$O" "$O-src"
    mkdir -p "$O-src"
    echo "$OPENSSL_SHA256  $R/openssl.tar.gz" | sha256sum -c
    tar -xzf $R/openssl.tar.gz -C "$O-src" --strip-components=1
    (cd "$O-src"
     PATH="$L:$PATH" ./Configure android-arm -D__ANDROID_API__=24 -DNO_SYSLOG --prefix="$O" --libdir=lib \
         --openssldir=/data/data/com.termux/files/usr/etc/tls no-shared no-tests no-apps no-docs no-srp no-module >/dev/null
     PATH="$L:$PATH" make -s -j "$JOBS" build_libs >/dev/null
     PATH="$L:$PATH" make -s install_dev >/dev/null)
    rm -rf "$O-src"
    touch "$O/done"
fi
export OPENSSL_DIR="$O" OPENSSL_STATIC=1 OPENSSL_NO_VENDOR=1
cd $R/codex/codex-rs
start=$(date +%s)
echo "release build start $(date -u) jobs=$JOBS"
timeout 14400 cargo build --release --locked --offline --target $T -p codex-cli --bin codex -j "$JOBS"
echo "compiled in $(( $(date +%s) - start ))s"
cp $CARGO_TARGET_DIR/$T/release/codex /out/codex.unstripped
"$L/llvm-strip" --strip-all -o /out/codex /out/codex.unstripped
"$L/llvm-readelf" -h -d /out/codex | grep -E "Class|Machine|Type|NEEDED|RUNPATH|RPATH"
if "$L/llvm-readelf" -d /out/codex | grep -E "NEEDED.*(libssl|libcrypto)"; then
    echo "OpenSSL was linked dynamically" >&2
    exit 1
fi
ls -l /out/codex /out/codex.unstripped
sha256sum /out/codex
