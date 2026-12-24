//
//  SignIn.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import Foundation
import MPVPlayer
import YTMusicKit

/// A browser (and, for Chromium-based ones, a profile) Encore can take the YouTube Music
/// sign-in from.
struct Browser: Equatable, CustomStringConvertible, Sendable {
    /// What yt-dlp's `--cookies-from-browser` takes: `chrome`, or `chrome:Profile 1`.
    var id: String
    var name: String
    var description: String { name }

    /// The browsers with a profile on this computer, in yt-dlp's support list. Chromium-based
    /// browsers with several profiles get one entry per profile, named as the browser shows it.
    static func installed() -> [Browser] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let env = ProcessInfo.processInfo.environment
        // (yt-dlp name, display name, Chromium-based, folders it may live in)
        #if os(Windows)
            let local = env["LOCALAPPDATA"] ?? "", roaming = env["APPDATA"] ?? ""
            let candidates: [(String, String, Bool, [String])] = [
                ("chrome", "Chrome", true, ["\(local)\\Google\\Chrome\\User Data"]),
                ("edge", "Edge", true, ["\(local)\\Microsoft\\Edge\\User Data"]),
                ("firefox", "Firefox", false, ["\(roaming)\\Mozilla\\Firefox\\Profiles"]),
                ("brave", "Brave", true, ["\(local)\\BraveSoftware\\Brave-Browser\\User Data"]),
                ("vivaldi", "Vivaldi", true, ["\(local)\\Vivaldi\\User Data"]),
            ]
        #else
            let config = env["XDG_CONFIG_HOME"] ?? "\(home)/.config"
            let candidates: [(String, String, Bool, [String])] = [
                ("chrome", "Chrome", true, ["\(config)/google-chrome"]),
                ("firefox", "Firefox", false, ["\(home)/.mozilla/firefox", "\(home)/snap/firefox/common/.mozilla/firefox",
                                               "\(home)/.var/app/org.mozilla.firefox/.mozilla/firefox"]),
                ("chromium", "Chromium", true, ["\(config)/chromium", "\(home)/snap/chromium/common/chromium"]),
                ("brave", "Brave", true, ["\(config)/BraveSoftware/Brave-Browser"]),
                ("edge", "Edge", true, ["\(config)/microsoft-edge"]),
                ("vivaldi", "Vivaldi", true, ["\(config)/vivaldi"]),
            ]
        #endif
        var browsers: [Browser] = []
        for (id, name, chromium, folders) in candidates {
            guard let folder = folders.first(where: { FileManager.default.fileExists(atPath: $0) }) else { continue }
            let localState = URL(fileURLWithPath: folder).appendingPathComponent("Local State")
            let profiles = chromium ? (try? Data(contentsOf: localState)).map(chromiumProfiles) ?? [] : []
            if profiles.count > 1 {
                browsers += profiles.map { Browser(id: "\(id):\($0.folder)", name: "\(name) – \($0.name)") }
            } else {
                browsers.append(Browser(id: id, name: name))
            }
        }
        return browsers
    }

    /// The profiles in a Chromium `Local State` file: folder ("Default", "Profile 1") and the
    /// name the browser shows, Default first, then in the order they were made.
    static func chromiumProfiles(localState: Data) -> [(folder: String, name: String)] {
        guard let json = try? JSONSerialization.jsonObject(with: localState) as? [String: Any],
              let cache = (json["profile"] as? [String: Any])?["info_cache"] as? [String: Any]
        else { return [] }
        func order(_ folder: String) -> Int {
            folder == "Default" ? -1 : Int(folder.split(separator: " ").last ?? "") ?? .max
        }
        let profiles = cache.map { folder, info in
            (folder: folder, name: ((info as? [String: Any])?["name"] as? String) ?? folder)
        }.sorted { order($0.folder) < order($1.folder) }
        // Two profiles can share a name; tell them apart by folder.
        let counts = Dictionary(grouping: profiles, by: \.name).mapValues(\.count)
        return profiles.map { counts[$0.name, default: 0] > 1 ? ($0.folder, "\($0.name) (\($0.folder))") : $0 }
    }
}

/// The YouTube sign-in, read from the listener's browser the way macOS Encore reads
/// Safari's: the cookies stay in the browser, which keeps them fresh, and Encore keeps
/// them only in memory, re-reading them every few minutes. Only the browser's name is
/// saved (settings.json).
final class SignInStore: @unchecked Sendable {
    enum Failure: Error, CustomStringConvertible {
        /// The browser has no YouTube sign-in.
        case notSignedIn(Browser)
        case unreadable(String)

        var description: String {
            switch self {
            case .notSignedIn(let browser): "\(browser.name) isn't signed in to YouTube Music"
            case .unreadable(let message): message
            }
        }
    }

    /// Chrome's desktop user agent, to go with browser cookies.
    #if os(Windows)
        private static let platform = "Windows NT 10.0; Win64; x64"
    #else
        private static let platform = "X11; Linux x86_64"
    #endif
    static let userAgent =
        "Mozilla/5.0 (\(platform)) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36"
    private static let refreshInterval: TimeInterval = 10 * 60

    private let lock = NSLock()
    private let settingsFile: URL
    private var ytdlpPath: String? {
        get { lock.withLock { _ytdlpPath } }
        set { lock.withLock { _ytdlpPath = newValue } }
    }
    private var _ytdlpPath: String?
    private var auth: BrowserAuth?
    private var readAt: Date?
    private(set) var browser: Browser?
    /// Signed in through Encore's own YouTube window (Windows) instead of a browser.
    private(set) var isInApp = false
    private var warnings: [String] = []

    init(ytdlpPath: String?) {
        _ytdlpPath = ytdlpPath
        settingsFile = Self.configFolder.appendingPathComponent("settings.json")
        if let data = try? Data(contentsOf: settingsFile),
           let saved = try? JSONDecoder().decode(Settings.self, from: data) {
            isInApp = saved.inApp ?? false
            if let id = saved.signInBrowser { browser = Browser.installed().first { $0.id == id } }
        }
    }

    /// Reads cookies with this yt-dlp from now on (after an update).
    func use(ytdlpPath: String?) { self.ytdlpPath = ytdlpPath }

    /// The sign-in for the next request (YTMusic's auth provider). Never blocks.
    func currentAuth() -> BrowserAuth? {
        lock.withLock { auth }
    }

    /// What yt-dlp warned about while reading the cookies last time (e.g. cookies it
    /// couldn't decrypt), for explaining a sign-in YouTube doesn't accept.
    var lastWarnings: [String] {
        lock.withLock { warnings }
    }

    /// Whether the cookies are old enough to read again.
    var isStale: Bool {
        lock.withLock { browser != nil && (readAt.map { -$0.timeIntervalSinceNow > Self.refreshInterval } ?? true) }
    }

    /// Reads `browser`'s YouTube cookies and, if it's signed in, starts using it.
    func signIn(with browser: Browser) async throws {
        let auth = try await read(browser)
        lock.withLock {
            self.browser = browser
            self.auth = auth
            readAt = Date()
        }
        save(Settings(signInBrowser: browser.id))
    }

    /// Uses the sign-in from Encore's own YouTube window.
    func use(_ auth: BrowserAuth) {
        lock.withLock { browser = nil; self.auth = auth; readAt = Date(); isInApp = true; warnings = [] }
        save(Settings(signInBrowser: nil, inApp: true))
    }

    /// Reads the saved browser's cookies again. Keeps the old sign-in if that fails,
    /// except when the browser itself has signed out.
    func refresh() async throws {
        guard let browser = lock.withLock({ self.browser }) else { return }
        do {
            let auth = try await read(browser)
            lock.withLock { self.auth = auth; readAt = Date() }
        } catch Failure.notSignedIn(let browser) {
            lock.withLock { self.auth = nil; readAt = Date() }
            throw Failure.notSignedIn(browser)
        }
    }

    /// Stops using the browser's sign-in. The browser itself stays signed in.
    func signOut() {
        lock.withLock { browser = nil; auth = nil; readAt = nil; isInApp = false }
        save(Settings(signInBrowser: nil))
    }

    // MARK: Reading the browser

    private func read(_ browser: Browser) async throws -> BrowserAuth {
        guard let ytdlpPath else { throw Failure.unreadable("yt-dlp not found") }
        // yt-dlp decrypts the browser's cookie store and writes a cookies.txt; it lives
        // only until it's parsed, in a folder only this user can open.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("encore-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        let jar = folder.appendingPathComponent("cookies.txt")

        // yt-dlp can't fetch an "encore:" URL, so it fails at once without going online,
        // and still saves the cookies it loaded on the way out. So the exit status says
        // nothing: the cookies.txt it wrote is what counts.
        let (_, _, errors) = try await runProcess(ytdlpPath, [
            "--ignore-config", "--skip-download",
            "--cookies-from-browser", browser.id, "--cookies", jar.path, "encore:cookies-only",
        ])
        let warnings = errors.split(separator: "\n")
            .filter { $0.hasPrefix("WARNING") && !$0.contains("JavaScript runtime") }
            .map { $0.replacingOccurrences(of: "WARNING: ", with: "") }
        lock.withLock { self.warnings = warnings }
        guard let text = try? String(contentsOf: jar, encoding: .utf8),
              text.contains("generated by yt-dlp") else {
            // The first error is why the cookies couldn't be read; the dummy URL's comes after.
            let message = errors.split(separator: "\n").first(where: { $0.contains("ERROR") }).map(String.init)
            throw Failure.unreadable(message ?? "couldn't read \(browser.name)'s cookies")
        }
        let cookies = Self.youtubeCookies(netscape: text)
        let signInCookies = cookies.filter { $0.name == "SAPISID" || $0.name == "__Secure-3PAPISID" }
        guard !signInCookies.isEmpty else { throw Failure.notSignedIn(browser) }
        // Signed in, but yt-dlp couldn't decrypt the cookies: an older yt-dlp than the
        // browser's cookie encryption.
        guard signInCookies.contains(where: { !$0.value.isEmpty }) else {
            throw Failure.unreadable("""
                yt-dlp at \(ytdlpPath) couldn't decrypt \(browser.name)'s cookies. Update it \
                (Preferences → yt-dlp → Check for updates), then sign in again.
                """)
        }
        return try BrowserAuth(cookie: cookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; "),
                               userAgent: Self.userAgent)
    }

    struct Cookie: Equatable {
        var domain: String
        var name: String
        var value: String
    }

    /// The unexpired youtube.com cookies in a Netscape cookies.txt, one per name (the
    /// site-wide `.youtube.com` one wins).
    static func youtubeCookies(netscape text: String, now: Date = Date()) -> [Cookie] {
        var cookies: [Cookie] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            // HttpOnly cookies are written as "#HttpOnly_<domain>"; other # lines are comments.
            var line = Substring(raw)
            if line.hasPrefix("#HttpOnly_") { line = line.dropFirst("#HttpOnly_".count) }
            else if line.hasPrefix("#") { continue }
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count >= 7 else { continue }
            let domain = String(fields[0])
            guard domain == "youtube.com" || domain.hasSuffix(".youtube.com") else { continue }
            if let expiry = Double(fields[4]), expiry > 0, Date(timeIntervalSince1970: expiry) < now { continue }
            cookies.append(Cookie(domain: domain, name: String(fields[5]), value: String(fields[6])))
        }
        var seen = Set<String>()
        return cookies.sorted { $0.domain.hasPrefix(".") && !$1.domain.hasPrefix(".") }
            .filter { seen.insert($0.name).inserted }
    }

    // MARK: Settings

    private struct Settings: Codable {
        var signInBrowser: String?
        var inApp: Bool?
    }

    private func save(_ settings: Settings) {
        try? FileManager.default.createDirectory(at: Self.configFolder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(settings).write(to: settingsFile, options: .atomic)
    }

    /// ~/.config/encore on Linux, %APPDATA%\Encore on Windows.
    static var configFolder: URL {
        let env = ProcessInfo.processInfo.environment
        #if os(Windows)
            return URL(fileURLWithPath: env["APPDATA"] ?? NSTemporaryDirectory()).appendingPathComponent("Encore")
        #else
            let base = env["XDG_CONFIG_HOME"]
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config").path
            return URL(fileURLWithPath: base).appendingPathComponent("encore")
        #endif
    }
}
