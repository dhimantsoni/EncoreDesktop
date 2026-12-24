// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "EncoreDesktop",
    platforms: [.macOS(.v14)],
    dependencies: [
        // shortcut: local checkout on the linux-windows-support branch; switch to the
        // GitHub URL once that branch is merged and tagged.
        .package(path: "../YTMusicKit"),
        .package(url: "https://github.com/stackotter/swift-cross-ui", exact: "0.11.0"),
        // shortcut: unused here; caps a transitive dependency of SwiftCrossUI's Android
        // backend, whose 2.1 adds an AndroidMedia target that collides with AndroidKit's.
        .package(url: "https://github.com/swift-android-sdk/swift-android-native.git", "2.0.0"..<"2.1.0"),
    ],
    targets: [
        // libmpv: playback, gapless queue, and yt-dlp stream resolving via its ytdl hook.
        .systemLibrary(
            name: "CMPV",
            pkgConfig: "mpv",
            providers: [.apt(["libmpv-dev"])]
        ),
        .target(name: "MPVPlayer", dependencies: ["CMPV"]),
        // The app: SwiftCrossUI on GTK 4 (Linux) and WinUI (Windows).
        .executableTarget(
            name: "Encore",
            dependencies: [
                "MPVPlayer",
                .product(name: "YTMusicKit", package: "YTMusicKit"),
                .product(name: "SwiftCrossUI", package: "swift-cross-ui"),
                .product(name: "DefaultBackend", package: "swift-cross-ui"),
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
