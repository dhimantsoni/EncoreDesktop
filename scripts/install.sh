#!/usr/bin/env bash
#
#  install.sh
#  EncoreDesktop
#
#  Created by Dhimant Soni on 12/24/26.
#
# Builds Encore optimized and installs it for the current user: the app in ~/.local/bin, the
# yt-dlp and deno it runs in ~/.local/lib/encore, its launcher in ~/.local/share/applications
# and its icon in ~/.local/share/icons.
# `scripts/install.sh --uninstall` removes them again.
set -euo pipefail

ID=io.github.dhimantsoni.Encore
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PREFIX="${PREFIX:-$HOME/.local}"
BIN="$PREFIX/bin/encore"
TOOLS="$PREFIX/lib/encore"
APPS="$PREFIX/share/applications"
ICONS="$PREFIX/share/icons/hicolor"

refresh() {
    gtk4-update-icon-cache -q -t -f "$ICONS" 2>/dev/null || gtk-update-icon-cache -q -t -f "$ICONS" 2>/dev/null || true
    update-desktop-database -q "$APPS" 2>/dev/null || true
}

if [[ "${1:-}" == "--uninstall" ]]; then
    rm -f "$BIN" "$APPS/$ID.desktop"
    rm -rf "$TOOLS"
    rm -f "$ICONS"/*/apps/"$ID".png
    refresh
    echo "Removed Encore."
    exit 0
fi

cd "$ROOT"
[[ -f "$HOME/.local/share/swiftly/env.sh" ]] && source "$HOME/.local/share/swiftly/env.sh"
# The Swift runtime goes inside the app, so it keeps working after Swift is updated.
swift build -c release --static-swift-stdlib --product Encore
BUILT="$(swift build -c release --static-swift-stdlib --show-bin-path)/Encore"

install -Dm755 -s "$BUILT" "$BIN"  # -s: without debug symbols
rm -rf "$TOOLS" && scripts/fetch-tools.sh "$TOOLS"
install -d "$APPS"
sed "s|@BINARY@|$BIN|" "data/$ID.desktop.in" > "$APPS/$ID.desktop"
for icon in data/icons/hicolor/*/apps/"$ID".png; do
    size="$(basename "$(dirname "$(dirname "$icon")")")"
    install -Dm644 "$icon" "$ICONS/$size/apps/$ID.png"
done
refresh
echo "Installed Encore to $BIN. Find it in your apps as Encore."
