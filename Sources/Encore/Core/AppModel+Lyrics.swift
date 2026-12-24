//
//  AppModel+Lyrics.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import Foundation
import YTMusicKit

/// The lyrics of the song playing, as the lyrics panel shows them.
enum LyricsState: Equatable, Sendable {
    case none
    case loading(videoId: String)
    case loaded(videoId: String, Lyrics)
    /// YouTube has no lyrics for it.
    case unavailable(videoId: String)
    case failed(videoId: String, String)

    var videoId: String? {
        switch self {
        case .none: nil
        case .loading(let id), .loaded(let id, _), .unavailable(let id), .failed(let id, _): id
        }
    }
}

extension AppModel {
    /// Load the playing song's lyrics, unless they're loaded or loading already.
    @MainActor
    func loadLyrics() async {
        guard showLyrics, let videoId = nowPlaying?.videoId, lyrics.videoId != videoId else { return }
        lyrics = .loading(videoId: videoId)
        let result: LyricsState
        do {
            // The lyrics' id comes with the song's "Up next" queue.
            let queue = try await api.watchQueue(videoId: videoId)
            if let browseId = queue.lyricsBrowseId, let found = try await api.lyrics(browseId: browseId) {
                result = .loaded(videoId: videoId, found)
            } else {
                result = .unavailable(videoId: videoId)
            }
        } catch {
            result = .failed(videoId: videoId, "Couldn't load lyrics: \(error)")
        }
        // Only if it's still the song playing.
        guard nowPlaying?.videoId == videoId else { return }
        lyrics = result
    }
}
