//
//  Context.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import YTMusicKit

/// What every page and component reaches for: the model, and opening pages.
@MainActor
final class Context {
    let model: AppModel
    /// Open a playlist, album or artist on top of the current page.
    var open: (Destination) -> Void = { _ in }
    var signIn: () -> Void = {}

    init(model: AppModel) { self.model = model }

    /// Play an album or playlist, or an artist's top songs, without opening it.
    func play(_ destination: Destination) {
        model.isLoading = true
        Task {
            do {
                let tracks = try await model.fetchPage(destination).tracks
                if tracks.isEmpty { model.isLoading = false } else { model.play(tracks, from: 0) }
            } catch {
                model.isLoading = false
                model.status = "Couldn't play \(destination.title): \(error)"
            }
        }
    }

    /// Play a song (with the songs around it as the queue), or open an album, playlist or artist.
    func activate(_ item: SearchResult, among items: [SearchResult]) {
        if let track = item.track {
            let tracks = items.compactMap(\.track)
            model.play(tracks, from: tracks.firstIndex(of: track) ?? 0)
        } else if let destination = item.destination {
            open(destination)
        }
    }
}
