//
//  TrackRow.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import YTMusicKit

/// A song as a row: artwork, title, artists, length. The playing song's title shows in the
/// accent colour.
@MainActor
enum TrackRow {
    static func view(_ track: Track, ctx: Context, artwork: Bool = true,
                     action: @escaping @MainActor () -> Void) -> Obj {
        let look = ctx.model.appearance
        let title = W.label(track.title, "track-title")
        let artists = W.label(track.artistNames, "caption", "dim-label")
        let text = W.vbox(spacing: 2, [title, artists])
        W.align(text, v: GTK_ALIGN_CENTER)
        W.expand(text, h: true)
        let row = W.hbox(spacing: 12)
        if artwork {
            let size = Int32(look.density.rowArtwork)
            W.append(row, Artwork.view(track.thumbnails, size: size))
        }
        W.append(row, text)
        if let duration = track.duration, duration > 0 {
            let length = W.label(formatTime(duration), "caption", "dim-label", "numeric")
            W.align(length, v: GTK_ALIGN_CENTER)
            W.append(row, length)
        }
        let button = W.clickable(row, "track-row", action: action)
        let model = ctx.model
        bind(button) {
            W.setClass(button, "now-playing", model.nowPlaying?.videoId == track.videoId)
        }
        return button
    }
}
