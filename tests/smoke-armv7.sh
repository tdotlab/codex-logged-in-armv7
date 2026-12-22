#!/bin/bash
# Installs the armv7 packages from OUT in Termux's own 32-bit image under QEMU and starts
# Codex there, with Termux's OpenSSL libraries gone: an upgrade there replaces them, and that
# must not stop Codex. No sign-in and no model turn. Needs docker and qemu-user-static (with
# its binfmt handler registered).
#
#   tests/smoke-armv7.sh OUT
set -euo pipefail
OUT=$(cd "${1:?usage: smoke-armv7.sh OUT}" && pwd)
IMAGE=${IMAGE:-termux/termux-docker:arm}
BIN=/data/data/com.termux/files/usr/bin

termux() { # seconds, script; as Termux's user, with OUT at /out
    timeout "$1" docker run --rm --platform linux/arm --security-opt seccomp=unconfined \
        --user 1000:1000 -v "$OUT:/out:ro" --entrypoint $BIN/bash "$IMAGE" -ec "$2"
}

# Once the libraries are gone only bash's own commands are safe: coreutils needs them too.
start='
    rm -f $PREFIX/lib/libssl.so* $PREFIX/lib/libcrypto.so*
    codex --version
    # Two requests over the protocol the TUI and Tenrex use.
    coproc SERVER { codex app-server 2>/dev/null; }
    echo "{\"id\":1,\"method\":\"initialize\",\"params\":{\"clientInfo\":{\"name\":\"smoke\",\"version\":\"0\"}}}" >&${SERVER[1]}
    echo "{\"method\":\"initialized\"}" >&${SERVER[1]}
    echo "{\"id\":2,\"method\":\"account/read\",\"params\":{}}" >&${SERVER[1]}
    while read -rt 60 -u ${SERVER[0]} line; do
        case $line in *\"id\":2,\"result\"*) echo "app-server answers"; kill $SERVER_PID; exit 0 ;; esac
    done
    echo "no answer from app-server"; exit 1'

echo "== package"
termux 300 "dpkg --install /out/codex-termux-armv7_*_arm.deb; $start"
echo "== tarball"
termux 300 "tar -xzf /out/codex-termux-armv7-*-arm.tar.gz -C ~; sh ~/codex-termux-armv7-*/install.sh; $start"
echo "== ok"
