//
//  ShelfView.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import YTMusicKit

/// A titled carousel: cards side by side, or for song shelves (Quick picks, Listen again)
/// columns of four song rows, as music.youtube.com shows them.
@MainActor
enum ShelfView {
    static func view(_ shelf: Shelf, ctx: Context) -> Obj? {
        // Shelves of category buttons (Explore's Moods & genres) have no cards yet.
        guard !shelf.items.isEmpty else { return nil }
        let look = ctx.model.appearance
        let heading = W.vbox(spacing: 2)
        if let strapline = shelf.strapline, !strapline.isEmpty {
            W.append(heading, W.label(strapline.uppercased(), "caption-heading", "dim-label"))
        }
        W.append(heading, W.label(shelf.title, "title-3"))

        let spacing = Int32(look.density.spacing)
        let strip: Obj
        if shelf.isSongList && look.songShelves == .rows {
            strip = W.hbox(spacing: spacing + 8)
            for start in stride(from: 0, to: shelf.items.count, by: 4) {
                let column = W.vbox(spacing: 4)
                for item in shelf.items[start..<min(start + 4, shelf.items.count)] {
                    guard let track = item.track else { continue }
                    let row = TrackRow.view(track, ctx: ctx) { ctx.activate(item, among: shelf.items) }
                    W.size(row, width: 340)
                    W.append(column, row)
                }
                W.append(strip, column)
            }
        } else {
            strip = W.hbox(spacing: spacing)
            for item in shelf.items {
                W.append(strip, Card.view(item, look: look) { ctx.activate(item, among: shelf.items) })
            }
        }
        W.margins(strip, bottom: 10)
        return W.vbox(spacing: 12, [heading, W.scroller(strip, vertical: false)])
    }
}
