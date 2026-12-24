//
//  TrackList.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import YTMusicKit

/// Songs one under another; clicking one plays the list from there.
@MainActor
enum TrackList {
    // shortcut: builds every row up front; move to a GtkListView (rows built only while on
    // screen) if lists of thousands of songs feel slow.
    static func view(_ tracks: [Track], ctx: Context, artwork: Bool = true) -> Obj {
        let list = W.vbox(spacing: 2)
        append(tracks, from: 0, to: list, all: tracks, ctx: ctx, artwork: artwork)
        return list
    }

    /// Add `tracks` (which start at `offset` in `all`) to a list made by `view`.
    static func append(_ tracks: some Collection<Track>, from offset: Int, to list: Obj, all: [Track],
                       ctx: Context, artwork: Bool = true) {
        for (i, track) in tracks.enumerated() {
            W.append(list, TrackRow.view(track, ctx: ctx, artwork: artwork) {
                ctx.model.play(all, from: offset + i)
            })
        }
    }
}
