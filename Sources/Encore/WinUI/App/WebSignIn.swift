//
//  WebSignIn.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import Foundation
import WebView2Core
import WinSDK
import WindowsFoundation
import WinUI
import YTMusicKit

/// Signing in on Windows: YouTube's own sign-in page in a window of Encore's. Chrome and Edge
/// encrypt their cookies there so that no other app can use them, so there's no browser to
/// take the sign-in from, as on Linux.
///
/// The page runs in WebView2 with a profile only Encore uses, which stays signed in between
/// launches. Encore reads the YouTube cookies from it, never what's typed.
@MainActor
enum WebSignIn {
    private static var window: Window?
    private static var session: Session?

    /// Open the sign-in window, or bring it to the front.
    static func open(model: AppModel) {
        if let window { return (try? window.activate()) ?? () }
        session?.end()
        // A sign-in left half done carries on; only signing out starts over.
        let session = Session(forgetting: isForgetting, page: """
            https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fmusic.youtube.com%2F
            """)
        let window = Window()
        window.title = "Sign in to YouTube Music"
        window.content = session.view
        W.resize(window, width: 520, height: 760)
        self.window = window
        self.session = session
        model.signInMessage = nil
        window.closed.addHandler { _, _ in
            MainActor.assumeIsolated {
                session.end()
                self.window = nil
                if self.session === session { self.session = nil }
            }
        }
        session.onSignIn = { auth in
            model.signInMessage = "Signing in…"
            try? window.close()
            Task {
                await model.useSignIn(auth)
                guard model.account == nil else { return }
                // The message otherwise only shows in Settings.
                model.status = model.signInMessage
                // Turned down (not just offline): let another account be picked next time.
                if !model.signIn.isInApp { forget() }
            }
        }
        try? window.activate()
    }

    /// Pick up the sign-in from last time. The page loads out of sight in `root` for a few
    /// seconds, which also lets YouTube renew its cookies.
    static func restore(in root: Panel, model: AppModel) {
        guard model.signIn.isInApp, session == nil else {
            if isForgetting { forget() }
            return
        }
        let session = Session(forgetting: false, page: "https://music.youtube.com/")
        self.session = session
        let holder = Border()
        holder.width = 1
        holder.height = 1
        holder.opacity = 0
        holder.isHitTestVisible = false
        holder.isTabStop = false
        holder.child = session.view
        root.children.append(holder)
        func finish() {
            session.end()
            holder.child = nil
            if self.session === session { self.session = nil }
        }
        session.onSignIn = { auth in
            Task {
                await model.useSignIn(auth)
                try? await Task.sleep(for: .seconds(5))
                finish()
            }
        }
        Task {
            try? await Task.sleep(for: .seconds(45))
            defer { model.finishRestoringSignIn() }
            guard self.session === session, model.account == nil else { return }
            finish()
            model.signInMessage = "YouTube is no longer signed in. Sign in again."
        }
    }

    /// Sign out, and delete the profile with its cookies.
    static func signOut(model: AppModel) {
        model.signOut()
        session?.end()
        session = nil
        forget()
    }

    /// Delete the profile. WebView2's processes hold its files for a moment after closing, so
    /// a marker stays until it's gone: until then, signing in clears the cookies first and the
    /// next launch tries again.
    private static func forget() {
        try? FileManager.default.createDirectory(at: marker.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data().write(to: marker)
        Task {
            for _ in 0..<10 {
                guard session == nil else { return }
                try? FileManager.default.removeItem(at: folder)
                if !FileManager.default.fileExists(atPath: folder.path) {
                    try? FileManager.default.removeItem(at: marker)
                    return
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private static var isForgetting: Bool { FileManager.default.fileExists(atPath: marker.path) }
    private static var marker: URL { folder.deletingLastPathComponent().appendingPathComponent("signed-out") }

    fileprivate static let folder: URL = {
        let local = ProcessInfo.processInfo.environment["LOCALAPPDATA"] ?? NSTemporaryDirectory()
        return URL(fileURLWithPath: local).appendingPathComponent("Encore").appendingPathComponent("WebView2")
    }()
}

/// A web view on YouTube, watched until it's signed in.
@MainActor
private final class Session {
    let view = WebView2()
    var onSignIn: (BrowserAuth) -> Void = { _ in }
    private var watching: Task<Void, Never>?

    /// - Parameter forgetting: Start signed out, whatever the profile has.
    init(forgetting: Bool, page: String) {
        // WebView2 would put its profile beside Encore.exe.
        let path = WebSignIn.folder.path.replacingOccurrences(of: "/", with: "\\")
        _ = "WEBVIEW2_USER_DATA_FOLDER".withCString(encodedAs: UTF16.self) { name in
            path.withCString(encodedAs: UTF16.self) { SetEnvironmentVariableW(name, $0) }
        }
        view.source = Uri("about:blank")
        watching = Task { [weak self] in
            var started = false
            var skips = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(started ? 1000 : 100))
                guard !Task.isCancelled, let self else { return }
                guard let web = view.coreWebView2 else { continue }
                if !started {
                    started = true
                    if forgetting { try? web.cookieManager.deleteAllCookies() }
                    try? web.navigate(page)
                } else if skips < 3, web.source.hasPrefix("https://myaccount.google.com") {
                    // Signed in, but Google shows its account page (a Security Checkup, say)
                    // instead of going on to YouTube. Now that it's signed in, asking again does.
                    skips += 1
                    try? web.navigate(page)
                    try? await Task.sleep(for: .seconds(4))
                } else if web.source.hasPrefix("https://music.youtube.com"), let auth = await readAuth(web) {
                    guard !Task.isCancelled else { return }
                    return onSignIn(auth)
                }
            }
        }
    }

    func end() {
        watching?.cancel()
        watching = nil
        try? view.close()
    }

    /// The page's YouTube cookies, if they're a sign-in.
    private func readAuth(_ web: CoreWebView2) async -> BrowserAuth? {
        let cookie: String? = await withCheckedContinuation { done in
            guard let reading = try? web.cookieManager.getCookiesAsync("https://music.youtube.com") else {
                return done.resume(returning: nil)
            }
            // Read here, on the UI thread, where WebView2 calls back: its objects only work there.
            reading.completed = { operation, status in
                guard status == .completed, let cookies = try? operation?.getResults() else {
                    return done.resume(returning: nil)
                }
                done.resume(returning: cookies.compactMap { $0.map { "\($0.name)=\($0.value)" } }.joined(separator: "; "))
            }
        }
        return cookie.flatMap { try? BrowserAuth(cookie: $0, userAgent: SignInStore.userAgent) }
    }
}
