//
//  Navigation.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import YTMusicKit

/// The sidebar's pages, as the macOS app has them: Home and Explore, then Library, then
/// your playlists. Search has no row: the search field opens it.
enum Section: Hashable, Sendable {
    case home, explore
    case recentlyAdded, artists, albums, songs, liked, history
    case playlist(Destination)
    case search

    static let top: [Section] = [.home, .explore]
    static let library: [Section] = [.recentlyAdded, .artists, .albums, .songs, .liked, .history]

    var title: String {
        switch self {
        case .home: "Home"
        case .explore: "Explore"
        case .recentlyAdded: "Recently added"
        case .artists: "Artists"
        case .albums: "Albums"
        case .songs: "Songs"
        case .liked: "Liked music"
        case .history: "History"
        case .playlist(let p): p.title
        case .search: "Search"
        }
    }

    /// The GTK symbolic icon, from icons every GTK theme has (Adwaita's).
    var gtkIcon: String {
        switch self {
        case .home: "go-home-symbolic"
        case .explore: "web-browser-symbolic"
        case .recentlyAdded: "document-open-recent-symbolic"
        case .artists: "audio-input-microphone-symbolic"
        case .albums: "media-optical-symbolic"
        case .songs: "audio-x-generic-symbolic"
        case .liked: "emote-love-symbolic"
        case .history: "preferences-system-time-symbolic"
        case .playlist: "view-list-symbolic"
        case .search: "system-search-symbolic"
        }
    }

    /// The Windows icon: a character of Segoe Fluent Icons (Segoe MDL2 Assets on Windows 10).
    var fluentIcon: String {
        switch self {
        case .home: "\u{E80F}"
        case .explore: "\u{E774}"
        case .recentlyAdded: "\u{E823}"
        case .artists: "\u{E720}"
        case .albums: "\u{E81E}"
        case .songs: "\u{EC4F}"
        case .liked: "\u{EB51}"
        case .history: "\u{E81C}"
        case .playlist: "\u{E90B}"
        case .search: "\u{E721}"
        }
    }

    /// The library shelf a Library row shows.
    var librarySection: LibrarySection? {
        switch self {
        case .recentlyAdded: .recent
        case .artists: .artists
        case .albums: .albums
        case .songs: .songs
        default: nil
        }
    }
}

/// What plays once a song, or the queue, is over.
enum RepeatMode: Sendable { case off, all, one }

/// A page opened from a card or row: a playlist, album or artist.
struct Destination: Hashable, Sendable {
    enum Kind: Hashable, Sendable { case playlist, album, artist }
    var kind: Kind
    var id: String
    var title: String

    static let likedSongs = Destination(kind: .playlist, id: "LM", title: "Liked music")
}

/// What a playlist, album or artist page shows once loaded.
struct OpenedPage: Sendable {
    var destination: Destination
    var title: String
    /// e.g. the artists and year of an album, or a playlist's owner.
    var subtitle: String?
    /// e.g. "12 songs • 48 minutes", or an artist's audience.
    var detail: String?
    var thumbnails: [Thumbnail]
    var tracks: [Track]
    /// Carousels under the tracks: "More from …", an artist's albums.
    var shelves: [Shelf]
    /// The playlist behind it, which is what saving it to the library takes.
    var playlistId: String?
    /// Whether it's in your library; nil when that doesn't apply (signed out, your own playlist).
    var inLibrary: Bool?
}

extension Track {
    var artistNames: String { artists.map(\.name).joined(separator: ", ") }
}

extension SearchResult {
    /// The line under a card's title.
    var subtitle: String? {
        switch self {
        case .song(let t), .video(let t), .episode(let t):
            return t.artistNames
        case .album(let a):
            return ([a.artists.map(\.name).joined(separator: ", ")] + [a.year].compactMap { $0 })
                .filter { !$0.isEmpty }.joined(separator: " • ")
        case .playlist(let p):
            return p.subtitle ?? p.authors.map(\.name).joined(separator: ", ")
        case .artist(let a):
            return a.subtitle
        case .other:
            return nil
        }
    }

    var thumbnails: [Thumbnail] {
        switch self {
        case .song(let t), .video(let t), .episode(let t): t.thumbnails
        case .album(let a): a.thumbnails
        case .playlist(let p): p.thumbnails
        case .artist(let a): a.thumbnails
        case .other: []
        }
    }

    var track: Track? {
        switch self {
        case .song(let t), .video(let t), .episode(let t): t
        default: nil
        }
    }

    var isArtist: Bool {
        if case .artist = self { true } else { false }
    }

    /// Where tapping it goes, for anything that isn't played straight away.
    var destination: Destination? {
        switch self {
        case .album(let a): Destination(kind: .album, id: a.browseId, title: a.title)
        case .playlist(let p): Destination(kind: .playlist, id: p.playlistId, title: p.title)
        case .artist(let a): Destination(kind: .artist, id: a.browseId, title: a.name)
        case .other(_, let title, let browseId?) where browseId.hasPrefix("VL"):
            Destination(kind: .playlist, id: String(browseId.dropFirst(2)), title: title)
        case .other(_, let title, let browseId?) where browseId.hasPrefix("MPRE"):
            Destination(kind: .album, id: browseId, title: title)
        case .other(_, let title, let browseId?) where browseId.hasPrefix("UC"):
            Destination(kind: .artist, id: browseId, title: title)
        default: nil
        }
    }
}
