//
//  AppModel.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import Foundation
import MPVPlayer
import Observation
import YTMusicKit

/// App state: navigation, the pages' content, sign-in, the play queue and playback status.
///
/// Observable property by property: each view updates only when something its body read
/// changes (the clock ticking redraws the player bar's time, not the page).
@Observable
final class AppModel {
    // MARK: Navigation and pages (loaded in AppModel+Browse.swift)

    /// The sidebar page; opening something from it stacks pages on top.
    var section: Section? = .home
    var stack: [Destination] = []
    var page: OpenedPage?
    var pageError: String?

    var home: Feed?
    var homeError: String?
    var loadingMoreHome = false

    var explore: Feed?
    var exploreError: String?

    var history: [HistorySection]?
    var historyError: String?

    /// Your playlists, listed in the sidebar.
    var sidebarPlaylists: [SearchResult] = []

    var librarySection: LibrarySection = .recent
    var library: [SearchResult] = []
    var libraryContinuation: String?
    var libraryError: String?
    var libraryLoading = false

    var appearance = Appearance.load() {
        didSet { if appearance != oldValue { appearance.save() } }
    }

    // MARK: Search, sign-in, playback

    var query = ""
    var results: [Track] = []
    var status: String?

    var queue: [Track] = []
    var current: Int?
    var position: Double = 0
    var duration: Double = 0
    var isPaused = true
    /// The yt-dlp in use, for Preferences.
    var ytdlpTool = Tools.ytdlp
    var ytdlpUpdate: ToolUpdate = .idle

    /// The lyrics panel is open; lyrics load only then.
    var showLyrics = false
    var lyrics: LyricsState = .none

    /// 0–100.
    var volume: Double = 100 {
        didSet { if volume != oldValue { run { try $0.setVolume(volume) } } }
    }

    /// Browsers the sign-in can come from, and the one picked.
    var browsers: [Browser]
    var chosenBrowser: Browser?
    /// The signed-in account's name; nil when signed out.
    var account: String?
    /// The signed-in account's photo.
    var accountPhoto: [Thumbnail] = []
    var signInMessage: String?
    /// Signing in: the browser isn't signed in to YouTube yet, so keep checking.
    var waitingForBrowser = false

    // Plumbing, not shown: views never need to update for these.
    @ObservationIgnored let api: YTMusic
    @ObservationIgnored let signIn: SignInStore
    @ObservationIgnored private var player: MPV?
    @ObservationIgnored var ytdlp = defaultYTDLP()

    /// How many queue entries are in mpv's playlist; entry i of the playlist is queue[i].
    @ObservationIgnored private var loaded = 0
    /// Bumped on every new queue, so loads for an old queue stop.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var signInRefresh: Task<Void, Never>?

    init() {
        let signIn = SignInStore(ytdlpPath: ytdlp?.path)
        self.signIn = signIn
        api = YTMusic(authProvider: { signIn.currentAuth() })
        browsers = Browser.installed()
        chosenBrowser = signIn.browser ?? browsers.first
        do {
            let player = try MPV()
            player.onEvent = { [weak self] event in
                Task { @MainActor in self?.apply(event) }
            }
            self.player = player
        } catch {
            status = "Playback unavailable: \(error)"
        }
        if ytdlp == nil { status = "Playback unavailable: yt-dlp not found" }
        if signIn.browser != nil {
            Task { @MainActor in await self.restoreSignIn() }
        }
    }

    var nowPlaying: Track? { current.flatMap { queue.indices.contains($0) ? queue[$0] : nil } }

    // MARK: Search

    @MainActor
    func search() async {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return }
        status = "Searching…"
        do {
            let page = try await api.search(query, filter: .songs)
            results = page.items.compactMap {
                if case .song(let track) = $0 { track } else { nil }
            }
            status = results.isEmpty ? "No songs found" : nil
        } catch {
            status = "Search failed: \(error)"
        }
    }

    // MARK: Sign-in

    /// Sign in with the YouTube Music sign-in of `chosenBrowser`. If that browser isn't
    /// signed in, keep checking until it is (or `cancelSignIn`).
    @MainActor
    func signInWithBrowser() async {
        guard let browser = chosenBrowser else { return }
        signInMessage = "Reading \(browser.name)'s sign-in…"
        waitingForBrowser = false
        while true {
            do {
                try await signIn.signIn(with: browser)
                waitingForBrowser = false
                await signedIn()
                return
            } catch SignInStore.Failure.notSignedIn {
                signInMessage = "Sign in to YouTube Music in \(browser.name). Encore picks it up as soon as you're in."
                waitingForBrowser = true
            } catch {
                signInMessage = "Couldn't sign in: \(error)"
                waitingForBrowser = false
                return
            }
            // Browsers write new cookies to disk a little after signing in.
            try? await Task.sleep(for: .seconds(5))
            guard waitingForBrowser, chosenBrowser == browser else { return }
        }
    }

    func cancelSignIn() {
        waitingForBrowser = false
        signInMessage = nil
    }

    func signOut() {
        signInRefresh?.cancel()
        signIn.signOut()
        ytdlp?.cookiesFromBrowser = nil
        account = nil
        accountPhoto = []
        signInMessage = nil
        library = []
        sidebarPlaylists = []
        history = nil
        if home != nil { Task { @MainActor in await loadHome() } }
    }

    /// Reads the saved browser's sign-in at launch.
    @MainActor
    private func restoreSignIn() async {
        do {
            try await signIn.refresh()
            if signIn.currentAuth() != nil { await signedIn() }
        } catch {
            signInMessage = "Not signed in: \(error)"
        }
    }

    @MainActor
    private func signedIn() async {
        ytdlp?.cookiesFromBrowser = signIn.browser?.id
        do {
            let info = try await api.accountInfo()
            account = info.name
            accountPhoto = info.thumbnails
            signInMessage = nil
            // Home and the library are personal now.
            Task { await loadSidebarPlaylists() }
            if home != nil { await loadHome() }
        } catch {
            // The cookies were read but YouTube answers as if signed out: stop sending them.
            let browser = signIn.browser?.name ?? "the browser"
            let warnings = signIn.lastWarnings
            signOut()
            signInMessage = "YouTube didn't accept \(browser)'s sign-in (\(error))."
                + (warnings.isEmpty ? "" : " yt-dlp warned: " + warnings.joined(separator: " "))
            FileHandle.standardError.write(Data("sign-in rejected: \(error); warnings: \(warnings)\n".utf8))
            return
        }
        keepSignInFresh()
    }

    /// Re-reads the browser's cookies every few minutes while signed in, as the browser
    /// rotates them.
    @MainActor
    private func keepSignInFresh() {
        signInRefresh?.cancel()
        signInRefresh = Task { @MainActor in
            while !Task.isCancelled, account != nil {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled, account != nil, signIn.isStale else { continue }
                do {
                    try await signIn.refresh()
                } catch SignInStore.Failure.notSignedIn {
                    ytdlp?.cookiesFromBrowser = nil
                    account = nil
                    accountPhoto = []
                    signInMessage = "Signed out: \(signIn.browser?.name ?? "the browser") is no longer signed in to YouTube."
                } catch {
                    // Keep the last good sign-in; try again next time.
                }
            }
        }
    }

    // MARK: Playback

    /// Play `tracks` from `index` on; the tracks after it become the queue.
    @MainActor
    func play(_ tracks: [Track], from index: Int) {
        queue = Array(tracks[index...])
        current = 0
        loaded = 0
        generation += 1
        loading?.cancel()
        loading = nil
        status = "Loading…"
        load(through: 1)
    }

    /// Resolve and add queue entries to mpv's playlist, in order, through `last`: the
    /// playing track plus the next, so the next one is ready before it's needed.
    @MainActor
    private func load(through last: Int) {
        let previous = loading
        let generation = generation
        loading = Task { @MainActor in
            await previous?.value
            while generation == self.generation, loaded <= last, loaded < queue.count {
                guard let player, let ytdlp else { return }
                let track = queue[loaded]
                do {
                    let url = try await ytdlp.playableURL(videoId: track.videoId)
                    guard generation == self.generation else { return }
                    if loaded == 0 { try player.play(url) } else { try player.append(url) }
                    loaded += 1
                    if status == "Loading…" { status = nil }
                } catch {
                    guard generation == self.generation else { return }
                    status = "Skipped \(track.title): \(error)"
                    queue.remove(at: loaded)
                }
            }
        }
    }

    func togglePause() { run { try $0.setPaused(!isPaused) } }
    func next() { run { try $0.next() } }
    func previous() { run { try $0.previous() } }
    func seek(to seconds: Double) { run { try $0.seek(to: seconds) } }
    func jump(to index: Int) { run { try $0.jump(to: index) } }

    private func run(_ action: (MPV) throws -> Void) {
        guard let player else { return }
        do { try action(player) } catch { status = "\(error)" }
    }

    @MainActor
    private func apply(_ event: MPV.Event) {
        switch event {
        case .position(let seconds):
            // time-pos fires many times a second; redraw only on whole seconds.
            if Int(seconds) != Int(position) { position = seconds }
        case .duration(let seconds): duration = seconds
        case .paused(let paused): isPaused = paused
        case .playlistIndex(let index):
            current = index
            position = 0
            if let index { load(through: index + 1) }
        case .failed(let message): status = "Couldn't play: \(message)"
        case .log(let line): FileHandle.standardError.write(Data("mpv \(line)\n".utf8))
        }
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return "\(total / 60):\(String(format: "%02d", total % 60))"
}
