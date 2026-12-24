// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "EncoreDesktop",
    platforms: [.macOS(.v14)],
    dependencies: [
        // shortcut: main rather than a release; switch to the next tag (after 0.12.0) once
        // one includes the Linux and Windows support.
        .package(url: "https://github.com/dhimantsoni/YTMusicKit", branch: "main"),
    ],
    targets: [
        // libmpv: playback and the gapless queue (Encore resolves streams with yt-dlp itself).
        .systemLibrary(
            name: "CMPV",
            pkgConfig: "mpv",
            providers: [.apt(["libmpv-dev"])]
        ),
        .target(name: "MPVPlayer", dependencies: ["CMPV"]),
        // GTK 4 and libadwaita, called directly: the Linux UI.
        .systemLibrary(
            name: "CAdw",
            pkgConfig: "libadwaita-1",
            providers: [.apt(["libadwaita-1-dev"])]
        ),
        // The app. Core/ is the shared model (sign-in, pages, queue, playback); GTK/ is the
        // Linux UI. Windows will get its own WinUI front end over the same core.
        .executableTarget(
            name: "Encore",
            dependencies: [
                "MPVPlayer",
                .product(name: "YTMusicKit", package: "YTMusicKit"),
                .target(name: "CAdw", condition: .when(platforms: [.linux])),
            ]
        ),
        .testTarget(name: "EncoreTests", dependencies: ["Encore"]),
        // Dev check: search and play through libmpv without the UI.
        .executableTarget(
            name: "encore-check",
            dependencies: ["MPVPlayer", .product(name: "YTMusicKit", package: "YTMusicKit")]
        ),
    ]
)
