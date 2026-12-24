# EncoreDesktop

Native YouTube Music client for Linux and Windows (personal use), in Swift: GTK 4 and libadwaita
on Linux, WinUI 3 on Windows. The Linux and Windows counterpart of the macOS app
[EncoreForYTMusic](https://github.com/dhimantsoni/EncoreForYTMusic).

- Home and Explore with mood chips, loading more as you scroll
- Your library: playlists, albums, artists, songs, Liked music and history
- Search, and playlist, album and artist pages
- Gapless playback through mpv, with a queue and volume
- Synced lyrics that follow the song; click a line to jump there
- The desktop's media controls (MPRIS): GNOME's and KDE's, media keys, headset buttons
- Sign-in from your browser's YouTube Music session
- Follows the system's light or dark style and accent colour; cards and spacing are adjustable
  in Preferences

| Repo | What |
|---|---|
| [YTMusicKit](https://github.com/dhimantsoni/YTMusicKit) | InnerTube API client (search, library, playlists, queue, lyrics), shared with the macOS app |
| EncoreDesktop (this) | the Linux app, its libmpv player and the `encore-check` dev tool |

## Installing

Add Encore's apt repository, then install it like any other package; `apt upgrade` keeps it
up to date:

```bash
sudo curl -fsSLo /usr/share/keyrings/encore-archive-keyring.gpg https://dhimantsoni.github.io/EncoreDesktop/encore-archive-keyring.gpg
sudo curl -fsSLo /etc/apt/sources.list.d/encore.sources https://dhimantsoni.github.io/EncoreDesktop/encore.sources
sudo apt update && sudo apt install encore
```

Or download the `.deb` from the [latest release](https://github.com/dhimantsoni/EncoreDesktop/releases/latest)
and install it with `sudo apt install ./encore_0.1.0_amd64.deb`.

It's built on Ubuntu 26.04 (amd64) and needs a system at least that new (glibc 2.43,
libadwaita 1.8). Encore then shows in your apps.

Encore finds streams with [yt-dlp](https://github.com/yt-dlp/yt-dlp), and yt-dlp unlocks some of
them with [deno](https://deno.com). Both come with Encore, in `/usr/lib/encore`, from their
official releases and checked against the checksums those releases publish. YouTube changes
often: when songs stop playing or signing in fails, Preferences → yt-dlp → Check for updates
installs the latest yt-dlp in `~/.local/share/encore/bin`, checked the same way. Encore uses
whichever of the two is newer.

### Windows (pre-release)

Download `Encore-<version>-windows-x64.zip` from the
[releases](https://github.com/dhimantsoni/EncoreDesktop/releases), unzip it anywhere and open
`Encore.exe`. It needs 64-bit Windows 11 and Microsoft's
[Windows App Runtime 1.5](https://learn.microsoft.com/windows/apps/windows-app-sdk/downloads-archive),
which Windows offers to download if it's missing, and a graphics driver with Vulkan. It isn't
signed, so SmartScreen may warn about it the first time.

Sign in with the button at the bottom of the sidebar: YouTube's own page opens in a window of
Encore's, which stays signed in until you sign out in Settings.

### Signing in (Linux)

Preferences (the menu at the top of the sidebar, or Ctrl+,) → Sign in: pick the browser profile
you're signed in to music.youtube.com with. Encore reads that session's cookies from the browser
every few minutes and keeps them only in memory; it saves just the browser's name.

## Building

Needs Swift 6 ([swiftly](https://www.swift.org/install/linux/)) and the development packages:

```bash
sudo apt install libgtk-4-dev libadwaita-1-dev libmpv-dev
```

```bash
swift run Encore
```

- `scripts/install.sh` builds an optimized copy and installs it for your user, under `~/.local`,
  with yt-dlp and deno in `~/.local/lib/encore` (`--uninstall` removes it).
- `scripts/build-deb.sh [version]` builds `dist/encore_<version>_<arch>.deb`.
- `scripts/fetch-tools.sh <folder>` puts the yt-dlp and deno that ship with Encore in a folder,
  verified against their releases' checksums; both scripts above use it. The versions are pinned
  in it (`YTDLP_VERSION=` and `DENO_VERSION=` override them).
- `scripts/publish-apt.sh dist/encore_<version>_<arch>.deb` adds it to the apt repository on the
  `gh-pages` branch, signs that with the "Encore apt repository" GPG key and pushes it.
- `swift run encore-check "query"` plays a search's top song through libmpv and prints the
  player's events; `encore-check home` shows how Home pages in, and `encore-check lyrics "query"`
  prints a song's lyrics, and `encore-check tools` which yt-dlp and runtime Encore would use.

On Windows, with Swift 6 and the Visual Studio 2022 C++ tools:

- `scripts\build-windows.ps1 -Run` fetches libmpv, yt-dlp and deno, builds Encore and opens it
  (`-Release` for an optimized build).
- `scripts\package-windows.ps1 -Version <version>` builds `dist\Encore-<version>-windows-x64.zip`,
  with the runtimes and licenses in it.

### Releasing

1. Raise the version in `MainMenu.swift` (About), raise `YTDLP_VERSION` in `fetch-tools.sh` to
   yt-dlp's latest release, and build the package:
   `scripts/build-deb.sh 0.2.0`.
2. Create the GitHub release `0.2.0` with `dist/encore_0.2.0_amd64.deb` attached.
3. `scripts/publish-apt.sh dist/encore_0.2.0_amd64.deb` puts it in the apt repository.

The repository's signing key (`EC0512D20B4695F8`) is only on the machine that made it; keep a
backup, or nobody can install updates signed with a new one without re-adding the key.

### Layout

| Folder | What |
|---|---|
| `Sources/Encore/Core` | the app's model: sign-in, pages, queue, playback, lyrics, artwork cache |
| `Sources/Encore/GTK` | the GTK UI: `App` (window, sidebar, menu, preferences, styles), `Toolkit` (Swift helpers over GTK), `Components`, `Pages`, `Player`, `Platform` (MPRIS) |
| `Sources/Encore/WinUI` | the WinUI 3 UI, laid out the same way |
| `Sources/MPVPlayer` | libmpv playback, yt-dlp stream resolving, and finding and updating yt-dlp and deno |
| `Sources/CAdw`, `Sources/CMPV` | the C headers that make GTK, libadwaita and libmpv callable from Swift |
| `data` | the desktop entry and the app icon |

The UI calls GTK and libadwaita directly through Swift's C interop. `Core` has no GTK in it, so a
native Windows front end can be built on it later.

## License

[MIT](LICENSE)
