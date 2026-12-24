#!/usr/bin/env bash
#
#  fetch-tools.sh
#  EncoreDesktop
#
#  Created by Dhimant Soni on 12/24/26.
#
# Puts the yt-dlp and deno that ship with Encore in a folder, as the macOS app's
# make-dmg.sh does: from their official GitHub releases, pinned here, and only if they match
# the checksums those releases publish. `scripts/fetch-tools.sh <folder>` writes yt-dlp,
# deno, their .version files and their licenses there. Override the versions with
# YTDLP_VERSION= and DENO_VERSION=. Downloads are kept in .build/vendor.
set -euo pipefail

YTDLP_VERSION="${YTDLP_VERSION:-2026.12.12}"
DENO_VERSION="${DENO_VERSION:-2.9.10}"
case "$(uname -m)" in
    x86_64) YTDLP_ASSET=yt-dlp_linux; DENO_TARGET=x86_64-unknown-linux-gnu ;;
    aarch64) YTDLP_ASSET=yt-dlp_linux_aarch64; DENO_TARGET=aarch64-unknown-linux-gnu ;;
    *) echo "error: no yt-dlp and deno builds for $(uname -m)" >&2; exit 1 ;;
esac

DEST="${1:?usage: $0 <folder>}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VENDOR="$ROOT/.build/vendor"
mkdir -p "$VENDOR" "$DEST/licenses"

# Downloads $2 to $1, unless it's already there.
fetch() {
    [[ -s "$1" ]] && return
    curl -fsSL --retry 3 -o "$1.part" "$2"
    mv -f "$1.part" "$1"
}
# Checks file $1 against the hex SHA-256 $2.
verify() {
    local actual; actual="$(sha256sum "$1" | cut -d' ' -f1)"
    if [[ -z "$2" || "$actual" != "$2" ]]; then
        echo "error: $1 doesn't match its published checksum; deleting it." >&2
        rm -f "$1"; exit 1
    fi
}

echo "› yt-dlp $YTDLP_VERSION" >&2
YT_URL="https://github.com/yt-dlp/yt-dlp/releases/download/$YTDLP_VERSION"
fetch "$VENDOR/$YTDLP_ASSET-$YTDLP_VERSION" "$YT_URL/$YTDLP_ASSET"
fetch "$VENDOR/yt-dlp-$YTDLP_VERSION.sums" "$YT_URL/SHA2-256SUMS"
verify "$VENDOR/$YTDLP_ASSET-$YTDLP_VERSION" "$(awk -v a="$YTDLP_ASSET" '$2 == a {print $1}' "$VENDOR/yt-dlp-$YTDLP_VERSION.sums")"

echo "› deno $DENO_VERSION" >&2
DENO_ZIP="deno-$DENO_TARGET.zip"
DENO_URL="https://github.com/denoland/deno/releases/download/v$DENO_VERSION"
fetch "$VENDOR/deno-$DENO_VERSION-$DENO_TARGET.zip" "$DENO_URL/$DENO_ZIP"
fetch "$VENDOR/deno-$DENO_VERSION-$DENO_TARGET.zip.sha256sum" "$DENO_URL/$DENO_ZIP.sha256sum"
verify "$VENDOR/deno-$DENO_VERSION-$DENO_TARGET.zip" "$(awk '{print $1; exit}' "$VENDOR/deno-$DENO_VERSION-$DENO_TARGET.zip.sha256sum")"

install -m 755 "$VENDOR/$YTDLP_ASSET-$YTDLP_VERSION" "$DEST/yt-dlp"
python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extract("deno", sys.argv[2])' \
    "$VENDOR/deno-$DENO_VERSION-$DENO_TARGET.zip" "$DEST"
chmod 755 "$DEST/deno"
echo "$YTDLP_VERSION" > "$DEST/yt-dlp.version"
echo "$DENO_VERSION" > "$DEST/deno.version"

# Their licenses travel with them (deno's MIT license requires it).
fetch "$VENDOR/deno-$DENO_VERSION.LICENSE.md" "https://raw.githubusercontent.com/denoland/deno/v$DENO_VERSION/LICENSE.md"
fetch "$VENDOR/yt-dlp-$YTDLP_VERSION.LICENSE" "https://raw.githubusercontent.com/yt-dlp/yt-dlp/$YTDLP_VERSION/LICENSE"
fetch "$VENDOR/yt-dlp-$YTDLP_VERSION.THIRD_PARTY" "https://raw.githubusercontent.com/yt-dlp/yt-dlp/$YTDLP_VERSION/THIRD_PARTY_LICENSES.txt"
cp "$VENDOR/deno-$DENO_VERSION.LICENSE.md" "$DEST/licenses/deno LICENSE.md"
cp "$VENDOR/yt-dlp-$YTDLP_VERSION.LICENSE" "$DEST/licenses/yt-dlp LICENSE.txt"
cp "$VENDOR/yt-dlp-$YTDLP_VERSION.THIRD_PARTY" "$DEST/licenses/yt-dlp THIRD_PARTY_LICENSES.txt"
