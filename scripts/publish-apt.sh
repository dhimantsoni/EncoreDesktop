#!/usr/bin/env bash
#
#  publish-apt.sh
#  EncoreDesktop
#
#  Created by Dhimant Soni on 12/24/26.
#
# Adds .deb files to the apt repository on the gh-pages branch (served by GitHub Pages at
# https://dhimantsoni.github.io/EncoreDesktop), signs it and pushes it.
# `scripts/publish-apt.sh dist/encore_0.1.0_amd64.deb [...]`. Signs with the key
# "Encore apt repository" (GPG_KEY= to use another); GnuPG asks for its passphrase.
set -euo pipefail

KEY="${GPG_KEY:-Encore apt repository}"
SUITE=stable
COMPONENT=main
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[[ $# -gt 0 ]] || { echo "usage: $0 package.deb [...]" >&2; exit 1; }
DEBS=()
for deb in "$@"; do DEBS+=("$(cd "$(dirname "$deb")" && pwd)/$(basename "$deb")"); done

cd "$ROOT"
SITE="$(mktemp -d)"
trap 'git worktree remove --force "$SITE" 2>/dev/null || rm -rf "$SITE"' EXIT
if git ls-remote --exit-code --heads origin gh-pages >/dev/null; then
    git fetch -q origin gh-pages
    git worktree add -q "$SITE" FETCH_HEAD
else
    git worktree add -q --detach "$SITE"
    (cd "$SITE" && git switch -q --orphan gh-pages && git rm -rqf --ignore-unmatch .)
fi
cd "$SITE"

# The packages, Debian style: pool/ holds every version ever published.
for deb in "${DEBS[@]}"; do
    name="$(dpkg-deb -f "$deb" Package)"
    install -Dm644 "$deb" "pool/$COMPONENT/${name:0:1}/$name/$(basename "$deb")"
done

DIST="dists/$SUITE"
rm -rf "$DIST"
ARCHES=()
for arch in $(find pool -name '*.deb' -exec dpkg-deb -f {} Architecture \; | sort -u); do
    ARCHES+=("$arch")
    mkdir -p "$DIST/$COMPONENT/binary-$arch"
    dpkg-scanpackages --multiversion --arch "$arch" pool /dev/null 2>/dev/null > "$DIST/$COMPONENT/binary-$arch/Packages"
    gzip -9nk "$DIST/$COMPONENT/binary-$arch/Packages"
done

# Release: what's here, with checksums apt checks against.
{
    echo "Origin: Encore"
    echo "Label: Encore"
    echo "Suite: $SUITE"
    echo "Codename: $SUITE"
    echo "Architectures: ${ARCHES[*]}"
    echo "Components: $COMPONENT"
    echo "Description: Encore, a YouTube Music player for Linux"
    echo "Date: $(LC_ALL=C date -Ru)"
    for sum in SHA256:sha256sum SHA512:sha512sum; do
        echo "${sum%%:*}:"
        (cd "$DIST" && find "$COMPONENT" -type f | sort | while read -r file; do
            printf ' %s %16d %s\n' "$("${sum#*:}" "$file" | cut -d' ' -f1)" "$(stat -c %s "$file")" "$file"
        done)
    done
} > "$DIST/Release"
gpg --batch --yes --local-user "$KEY" --clearsign -o "$DIST/InRelease" "$DIST/Release"
gpg --batch --yes --local-user "$KEY" --armor --detach-sign -o "$DIST/Release.gpg" "$DIST/Release"
gpg --export "$KEY" > encore-archive-keyring.gpg

cat > encore.sources <<SOURCES
Types: deb
URIs: https://dhimantsoni.github.io/EncoreDesktop
Suites: $SUITE
Components: $COMPONENT
Signed-By: /usr/share/keyrings/encore-archive-keyring.gpg
SOURCES
cat > index.html <<'HTML'
<!doctype html>
<meta charset="utf-8">
<title>Encore apt repository</title>
<p>The apt repository for <a href="https://github.com/dhimantsoni/EncoreDesktop">Encore</a>.
See its README for how to add it.</p>
HTML
touch .nojekyll

git add -A
git -c user.name="Dhimant Soni" -c user.email=dhimantsoni@icloud.com \
    commit -q -m "Publish $(for deb in "${DEBS[@]}"; do basename "$deb"; done | tr '\n' ' ')"
git push -q origin HEAD:gh-pages
echo "Published to gh-pages."
