//
//  AppModel+Browse.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import Foundation
import YTMusicKit

/// Loading Home, Library and the playlist, album and artist pages.
extension AppModel {
    // MARK: Opening things

    /// Play a song (with the songs around it as the queue), or open an album, playlist or artist.
    @MainActor
    func activate(_ item: SearchResult, among items: [SearchResult]) {
        if let track = item.track {
            let tracks = items.compactMap(\.track)
            play(tracks, from: tracks.firstIndex(of: track) ?? 0)
        } else if let destination = item.destination {
            open(destination)
        }
    }

    /// Go to a sidebar page, closing anything opened on top of the current one.
    func show(_ section: Section) {
        stack = []
        self.section = section
    }

    func open(_ destination: Destination) {
        stack.append(destination)
    }

    func back() {
        if !stack.isEmpty { stack.removeLast() }
    }

    /// The page on top: the last one opened, or the sidebar's playlist (Liked music included).
    var currentDestination: Destination? {
        if let opened = stack.last { return opened }
        switch section {
        case .liked: return .likedSongs
        case .playlist(let playlist): return playlist
        default: return nil
        }
    }

    // MARK: Home

    @MainActor
    func loadHome(params: String? = nil) async {
        // It would come back as anyone's Home; signing in loads yours.
        guard !isRestoringSignIn else { return }
        homeError = nil
        homeLoads += 1
        let load = homeLoads
        do {
            var feed = try await api.home(params: params)
            // Another chip, or signing in, has asked again meanwhile.
            guard load == homeLoads else { return }
            // Shelves are named by title and position, which two feeds can share: tell them
            // apart, so the page shows the new one.
            for i in feed.shelves.indices { feed.shelves[i].id = "\(load) \(feed.shelves[i].id)" }
            home = feed
        } catch {
            guard load == homeLoads else { return }
            homeError = "Couldn't load Home: \(error)"
        }
    }

    /// Last time's sign-in is in use, or can't be: without it, Home is the signed-out one.
    @MainActor
    func finishRestoringSignIn() {
        guard isRestoringSignIn else { return }
        isRestoringSignIn = false
        if account == nil { Task { await loadHome() } }
    }

    /// Mood chips toggle: tapping the selected one goes back to the full Home.
    @MainActor
    func select(_ chip: Chip) async {
        await loadHome(params: chip.isSelected ? nil : chip.params)
    }

    @MainActor
    func loadMoreHome() async {
        guard let continuation = home?.continuation, !loadingMoreHome else { return }
        loadingMoreHome = true
        defer { loadingMoreHome = false }
        let load = homeLoads
        do {
            let more = try await api.feedMore(continuation: continuation)
            guard load == homeLoads else { return }
            home?.shelves += more.shelves
            home?.continuation = more.continuation
        } catch {
            homeError = "Couldn't load more: \(error)"
        }
    }

    // MARK: Explore and History

    @MainActor
    func loadExplore() async {
        exploreError = nil
        do { explore = try await api.explore() } catch { exploreError = "Couldn't load Explore: \(error)" }
    }

    @MainActor
    func loadHistory() async {
        historyError = nil
        guard account != nil else { return }
        do { history = try await api.history() } catch { historyError = "Couldn't load your history: \(error)" }
    }

    // MARK: Sidebar playlists

    /// All your playlists, for the sidebar (a few pages at most).
    @MainActor
    func loadSidebarPlaylists() async {
        guard account != nil else { sidebarPlaylists = []; return }
        do {
            var page = try await api.library(.playlists)
            var items = page.items
            var pages = 1
            while let next = page.continuation, pages < 8 {
                page = try await api.libraryMore(continuation: next)
                items += page.items
                pages += 1
            }
            // Liked music has its own row above.
            sidebarPlaylists = items.filter {
                guard let d = $0.destination, d.kind == .playlist else { return false }
                return d.id != "LM" && d.id != "VLLM"
            }
        } catch {
            print("sidebar playlists: \(error)")
        }
    }

    // MARK: Library

    @MainActor
    func loadLibrary(_ section: LibrarySection) async {
        librarySection = section
        library = []
        libraryContinuation = nil
        libraryError = nil
        guard account != nil else { return }
        libraryLoading = true
        defer { libraryLoading = false }
        do {
            let page = try await api.library(section)
            guard librarySection == section else { return }
            library = page.items
            libraryContinuation = page.continuation
        } catch {
            libraryError = "Couldn't load your library: \(error)"
        }
    }

    @MainActor
    func loadMoreLibrary() async {
        guard let continuation = libraryContinuation, !libraryLoading else { return }
        let section = librarySection
        libraryLoading = true
        defer { libraryLoading = false }
        do {
            let page = try await api.libraryMore(continuation: continuation)
            guard librarySection == section else { return }
            library += page.items
            libraryContinuation = page.continuation
        } catch {
            libraryError = "Couldn't load more: \(error)"
        }
    }

    // MARK: Playlist, album and artist pages

    @MainActor
    func loadPage(_ destination: Destination) async {
        page = nil
        pageError = nil
        do {
            let loaded = try await fetchPage(destination)
            // Only if it's still the page on top.
            guard currentDestination == destination else { return }
            page = loaded
        } catch {
            guard currentDestination == destination else { return }
            pageError = "Couldn't open \(destination.title): \(error)"
        }
    }

    /// A playlist, album or artist page's content.
    func fetchPage(_ destination: Destination) async throws -> OpenedPage {
        let loaded: OpenedPage
        switch destination.kind {
        case .playlist:
            let p = try await api.playlist(destination.id, limit: 500)
            loaded = OpenedPage(
                destination: destination, title: p.title,
                subtitle: p.subtitle ?? p.authors.map(\.name).joined(separator: ", "),
                detail: p.secondSubtitle, thumbnails: p.thumbnails, tracks: p.tracks, shelves: [],
                playlistId: p.playlistId, inLibrary: p.inLibrary)
        case .album:
            let a = try await api.album(destination.id)
            let subtitle = [a.kind, a.artists.map(\.name).joined(separator: ", "), a.year]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " • ")
            loaded = OpenedPage(
                destination: destination, title: a.title, subtitle: subtitle,
                detail: a.secondSubtitle, thumbnails: a.thumbnails, tracks: a.tracks, shelves: a.shelves,
                playlistId: a.playlistId, inLibrary: a.inLibrary)
        case .artist:
            let a = try await api.artist(destination.id)
            loaded = OpenedPage(
                destination: destination, title: a.name, subtitle: a.audience,
                detail: a.subscribers.map { "\($0) subscribers" }, thumbnails: a.banner,
                tracks: a.topSongs.map(\.track), shelves: a.shelves)
        }
        return loaded
    }

    @MainActor
    func shuffle(_ tracks: [Track]) {
        guard !tracks.isEmpty else { return }
        play(tracks.shuffled(), from: 0)
    }
}
