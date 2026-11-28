#!/bin/sh
set -eu
N=/work/android-ndk-r27d
L="$N/toolchains/llvm/prebuilt/linux-x86_64"
export CARGO_HOME=/work/cargo RUSTUP_TOOLCHAIN=1.100.0 CARGO_TARGET_DIR=/work/target
export CARGO_BUILD_JOBS=1 CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_DEV_INCREMENTAL=false
export CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_LINKER="$L/bin/armv7a-linux-androideabi24-clang"
export CC_armv7_linux_androideabi="$L/bin/armv7a-linux-androideabi24-clang"
export CXX_armv7_linux_androideabi="$L/bin/armv7a-linux-androideabi24-clang++"
export AR_armv7_linux_androideabi="$L/bin/llvm-ar"
export ANDROID_NDK_HOME="$N" ANDROID_NDK_ROOT="$N" OPENSSL_DIR=/work/termux-openssl OPENSSL_NO_VENDOR=1
export CMAKE_BUILD_PARALLEL_LEVEL=1 MAKEFLAGS=-j1
cd /work/source/codex-rs
exec timeout 14400 cargo build --locked --offline --target armv7-linux-androideabi -p codex-cli --bin codex -j 1
