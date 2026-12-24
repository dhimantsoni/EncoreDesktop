//
//  Card.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import YTMusicKit

/// An album, playlist, artist or song as a card: artwork, title, and the line under it.
@MainActor
enum Card {
    static func view(_ item: SearchResult, look: Appearance, action: @escaping @MainActor () -> Void) -> Obj {
        let size = Int32(look.cardSize.points)
        let round = look.roundArtists && item.isArtist
        let title = W.label(item.title, "card-title", lines: 2)
        gtk_label_set_max_width_chars(c(title), 1)
        W.size(title, width: size)
        let content = W.vbox(spacing: 8, [Artwork.view(item.thumbnails, size: size, round: round), title])
        if let subtitle = item.subtitle, !subtitle.isEmpty {
            let line = W.label(subtitle, "caption", "dim-label")
            gtk_label_set_max_width_chars(c(line), 1)
            W.size(line, width: size)
            W.append(content, line)
        }
        if round {
            gtk_label_set_xalign(c(title), 0.5)
        }
        let card = W.clickable(content, "card-button", action: action)
        gtk_widget_set_tooltip_text(c(card), item.title)
        W.align(card, v: GTK_ALIGN_START)
        return card
    }
}
