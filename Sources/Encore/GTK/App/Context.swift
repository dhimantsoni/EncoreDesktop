//
//  Context.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import YTMusicKit

/// What every page and component reaches for: the model, and opening pages.
@MainActor
final class Context {
    let model: AppModel
    /// Push a playlist, album or artist page onto the content pane.
    var open: (Destination) -> Void = { _ in }

    init(model: AppModel) { self.model = model }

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
