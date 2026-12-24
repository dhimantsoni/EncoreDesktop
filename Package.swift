// swift-tools-version: 5.10
import PackageDescription

// Each platform builds only its own front end.
#if os(Windows)
    let otherFrontEnds = ["GTK"]
#else
    let otherFrontEnds = ["WinUI"]
#endif

let package = Package(
    name: "EncoreDesktop",
    platforms: [.macOS(.v14)],
    dependencies: [
        // 0.13.0 is the first release that builds on Linux and Windows.
        .package(url: "https://github.com/dhimantsoni/YTMusicKit", .upToNextMinor(from: "0.13.0")),
        // WinUI 3 for Swift: the Windows UI. Needs the Windows App Runtime 1.5 to run.
        .package(url: "https://github.com/moreSwift/swift-winui", .upToNextMinor(from: "0.2.2")),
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
        // Swift's main queue inside WinUI's message loop (empty on Linux).
        .target(name: "CMainQueue"),
        // The app. Core/ is the shared model (sign-in, pages, queue, playback); GTK/ is the
        // Linux UI, and WinUI/ the Windows one.
        .executableTarget(
            name: "Encore",
            dependencies: [
                "MPVPlayer",
                .product(name: "YTMusicKit", package: "YTMusicKit"),
                .target(name: "CAdw", condition: .when(platforms: [.linux])),
                .target(name: "CMainQueue", condition: .when(platforms: [.windows])),
                .product(name: "WinUI", package: "swift-winui", condition: .when(platforms: [.windows])),
                .product(name: "WebView2Core", package: "swift-winui", condition: .when(platforms: [.windows])),
                .product(name: "UWP", package: "swift-winui", condition: .when(platforms: [.windows])),
                .product(name: "WinAppSDK", package: "swift-winui", condition: .when(platforms: [.windows])),
                .product(name: "WindowsFoundation", package: "swift-winui", condition: .when(platforms: [.windows])),
            ],
            exclude: otherFrontEnds
        ),
        .testTarget(name: "EncoreTests", dependencies: ["Encore", "MPVPlayer"]),
        // Dev check: search and play through libmpv without the UI.
        .executableTarget(
            name: "encore-check",
            dependencies: ["MPVPlayer", .product(name: "YTMusicKit", package: "YTMusicKit")]
        ),
    ]
)
