#!/bin/bash
# One stage of the bootstrap compile on a GitHub-hosted runner (6 h job limit).
# Restores the state a previous stage saved, compiles until done or until STAGE_MINUTES,
# then leaves either bootstrap-$ARCH.zip or state-$ARCH.tar in $OUT.
# Env: ARCH, PKG, TERMUX_PACKAGES_REF, STAGE_MINUTES (default 290), OUT (default ./out).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ARCH=${ARCH:?set ARCH to aarch64 or arm}
OUT=${OUT:-$PWD/out}
NAME=bootstrap-builder
IMAGE=ghcr.io/termux/package-builder:latest
mkdir -p "$OUT"

docker pull -q "$IMAGE"
docker run -d --init --name "$NAME" "$IMAGE" sleep infinity >/dev/null
docker exec -u root "$NAME" bash -c 'mkdir -p /home/builder/termux-packages && chown builder:builder /home/builder/termux-packages'
docker cp "$HERE/bootstrap.sh" "$NAME:/home/builder/bootstrap.sh"

# Packages built by an earlier stage: the built-package markers and the installed prefix
# under /data/data, and the .debs in output/. build-package.sh skips what is marked built.
if [ -f "$OUT/state-in.tar" ]; then
    docker cp "$OUT/state-in.tar" "$NAME:/tmp/state.tar"
    docker exec -u root "$NAME" bash -c '
        tar -xpf /tmp/state.tar -C / && rm /tmp/state.tar
        chown -R builder:builder /data /home/builder/termux-packages'
    rm "$OUT/state-in.tar"
    echo "restored: $(docker exec "$NAME" ls /data/data/.built-packages | wc -l) packages"
fi

# Source downloads and Maven Central fail now and then (a timeout from nano-editor.org,
# 429s during apt's Gradle step). Packages already built are skipped on a retry, so try
# again while the stage has time left.
deadline=$(( $(date +%s) + ${STAGE_MINUTES:-290} * 60 ))
for attempt in 1 2 3; do
    left=$(( deadline - $(date +%s) ))
    [ "$left" -gt 60 ] || { rc=124; break; }
    set +e
    docker exec -e ARCH="$ARCH" -e PKG="${PKG:-com.tenrex}" \
        -e TERMUX_PACKAGES_REF="${TERMUX_PACKAGES_REF:-master}" "$NAME" \
        timeout "${left}s" bash /home/builder/bootstrap.sh
    rc=$?
    set -e
    echo "bootstrap.sh attempt $attempt exit $rc"
    case "$rc" in 0|124) break ;; esac
    sleep 60
done

zip=/home/builder/termux-packages/bootstrap-$ARCH.zip
if [ "$rc" = 0 ] && docker exec "$NAME" test -s "$zip"; then
    docker cp "$NAME:$zip" "$OUT/bootstrap-$ARCH.zip"
    (cd "$OUT" && sha256sum "bootstrap-$ARCH.zip" | tee "bootstrap-$ARCH.zip.sha256")
    rm -rf /tmp/bs && mkdir -p /tmp/bs && unzip -q -o "$OUT/bootstrap-$ARCH.zip" -d /tmp/bs
    # Without these the second stage runs no postinst, and says so only on the phone.
    second=$(find /tmp/bs/etc/termux -name termux-bootstrap-second-stage.sh)
    grep -q '^export TERMUX_PACKAGE_MANAGER="apt"$' "$second"
    grep -q "^export TERMUX_PACKAGE_ARCH=\"$ARCH\"\$" "$second"
    # The renamed prefix must not mention com.termux outside comments, examples and docs.
    echo "files naming /data/data/com.termux:"
    grep -rl --binary-files=text '/data/data/com.termux' /tmp/bs || true
elif [ "$rc" = 124 ]; then
    # Out of time: stop everything, keep what is built for the next stage.
    docker restart "$NAME" >/dev/null
    docker exec -u root "$NAME" bash -c '
        cd / && tar -cpf /tmp/state.tar data/data home/builder/termux-packages/output $(ls -d data/TERMUX_ARCH 2>/dev/null)'
    docker cp "$NAME:/tmp/state.tar" "$OUT/state-$ARCH.tar"
    ls -l "$OUT/state-$ARCH.tar"
    echo "built so far: $(docker exec "$NAME" ls /data/data/.built-packages | wc -l) packages"
else
    exit "$rc"
fi
