#!/usr/bin/env bash
#
#  build-deb.sh
#  EncoreDesktop
#
#  Created by Dhimant Soni on 12/24/26.
#
# Builds Encore optimized and packs it as a .deb in dist/: the app in /usr/bin, the yt-dlp
# and deno it runs in /usr/lib/encore (see fetch-tools.sh), its launcher and icon under
# /usr/share. `scripts/build-deb.sh [version]`, default 0.1.0.
set -euo pipefail

ID=io.github.dhimantsoni.Encore
VERSION="${1:-0.1.0}"
ARCH="$(dpkg --print-architecture)"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

[[ -f "$HOME/.local/share/swiftly/env.sh" ]] && source "$HOME/.local/share/swiftly/env.sh"
# The Swift runtime goes inside the app: Debian and Ubuntu don't ship it.
swift build -c release --static-swift-stdlib --product Encore
BUILT="$(swift build -c release --static-swift-stdlib --show-bin-path)/Encore"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
PKG="$STAGE/encore"
install -Dm755 -s "$BUILT" "$PKG/usr/bin/encore"
install -d "$PKG/usr/share/applications"
sed "s|@BINARY@|/usr/bin/encore|" "data/$ID.desktop.in" > "$PKG/usr/share/applications/$ID.desktop"
for icon in data/icons/hicolor/*/apps/"$ID".png; do
    size="$(basename "$(dirname "$(dirname "$icon")")")"
    install -Dm644 "$icon" "$PKG/usr/share/icons/hicolor/$size/apps/$ID.png"
done
install -Dm644 LICENSE "$PKG/usr/share/doc/encore/copyright"
scripts/fetch-tools.sh "$PKG/usr/lib/encore"
mv "$PKG/usr/lib/encore/licenses" "$PKG/usr/share/doc/encore/third-party"

# Library dependencies, worked out from what the app links.
mkdir -p "$STAGE/debian"
printf 'Source: encore\n\nPackage: encore\nArchitecture: %s\n' "$ARCH" > "$STAGE/debian/control"
DEPENDS="$(cd "$STAGE" && dpkg-shlibdeps -O -e encore/usr/bin/encore -e encore/usr/lib/encore/deno 2>/dev/null | sed -n 's/^shlibs:Depends=//p')"
SIZE="$(du -sk "$PKG/usr" | cut -f1)"

install -d "$PKG/DEBIAN"
cat > "$PKG/DEBIAN/control" <<CONTROL
Package: encore
Version: $VERSION
Architecture: $ARCH
Maintainer: Dhimant Soni <dhimantsoni@icloud.com>
Installed-Size: $SIZE
Depends: $DEPENDS
Section: sound
Priority: optional
Homepage: https://github.com/dhimantsoni/EncoreDesktop
Description: YouTube Music player for the GNOME desktop
 Encore plays YouTube Music in a native GTK 4 and libadwaita app: Home,
 Explore, your library and playlists, search, synced lyrics, gapless
 playback through mpv, and the desktop's media controls.
 .
 yt-dlp and deno come with it, from their official releases; Preferences
 updates yt-dlp when YouTube changes.
CONTROL

mkdir -p dist
OUT="dist/encore_${VERSION}_${ARCH}.deb"
dpkg-deb --root-owner-group -Zxz --build "$PKG" "$OUT" >/dev/null
echo "$OUT"
