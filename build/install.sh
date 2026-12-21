#!/data/data/com.termux/files/usr/bin/sh
# Install from the unpacked tarball. Never overwrites an existing `codex` silently.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
prefix=${PREFIX:-/data/data/com.termux/files/usr}
dest=$prefix/bin/codex

[ -d "$prefix" ] || { echo "This installer is for Termux." >&2; exit 1; }
case "$(uname -m)" in
    armv7*|armv8l|arm) ;;
    *) echo "This build is for 32-bit ARM; this device reports $(uname -m)." >&2; exit 1 ;;
esac
[ -e "$prefix/etc/tls/cert.pem" ] || { echo "Missing certificates. Run: pkg install ca-certificates" >&2; exit 1; }
(cd "$here" && sha256sum -c SHA256SUMS >/dev/null) || { echo "Checksum mismatch." >&2; exit 1; }
if [ -e "$dest" ] || [ -L "$dest" ]; then
    backup=$dest.before-armv7.$(date +%Y%m%d%H%M%S)
    mv "$dest" "$backup"
    echo "Existing codex moved to $backup"
fi
cp "$here/codex" "$dest"
chmod 755 "$dest"
"$dest" --version
echo "Installed to $dest. Read README.md first: this build has no sandbox."
