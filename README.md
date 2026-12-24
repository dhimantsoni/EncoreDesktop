# EncoreDesktop

Native YouTube Music client for Linux (personal use), in Swift with GTK 4 and libadwaita, no
WebView. The Linux and Windows counterpart of the macOS app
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

Download the `.deb` from the [latest release](https://github.com/dhimantsoni/EncoreDesktop/releases/latest)
and install it:

```bash
sudo apt install ./encore_0.1.0_amd64.deb
```

It's built on Ubuntu 26.04 and needs a system at least that new (glibc 2.43, libadwaita 1.8).
Encore then shows in your apps.

Encore finds streams with [yt-dlp](https://github.com/yt-dlp/yt-dlp). The package recommends
the distribution's yt-dlp, but YouTube changes often, so a current one from yt-dlp's own releases
works better. Encore prefers one in `~/.local/bin`:

```bash
curl -L -o ~/.local/bin/yt-dlp https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_linux
chmod +x ~/.local/bin/yt-dlp
```

### Signing in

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

- `scripts/install.sh` builds an optimized copy and installs it for your user, under `~/.local`
  (`--uninstall` removes it).
- `scripts/build-deb.sh [version]` builds `dist/encore_<version>_<arch>.deb`.
- `swift run encore-check "query"` plays a search's top song through libmpv and prints the
  player's events; `encore-check home` shows how Home pages in, and `encore-check lyrics "query"`
  prints a song's lyrics.

### Layout

| Folder | What |
|---|---|
| `Sources/Encore/Core` | the app's model: sign-in, pages, queue, playback, lyrics, artwork cache |
| `Sources/Encore/GTK` | the GTK UI: `App` (window, sidebar, menu, preferences, styles), `Toolkit` (Swift helpers over GTK), `Components`, `Pages`, `Player`, `Platform` (MPRIS) |
| `Sources/MPVPlayer` | libmpv playback and yt-dlp stream resolving |
| `Sources/CAdw`, `Sources/CMPV` | the C headers that make GTK, libadwaita and libmpv callable from Swift |
| `data` | the desktop entry and the app icon |

The UI calls GTK and libadwaita directly through Swift's C interop. `Core` has no GTK in it, so a
native Windows front end can be built on it later.

## License

[MIT](LICENSE)
