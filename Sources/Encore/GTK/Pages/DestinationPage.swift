//
//  DestinationPage.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import Foundation
import YTMusicKit

/// A playlist, album or artist: big artwork and title, Play and Shuffle, the songs, then
/// shelves such as "More from" or an artist's albums.
@MainActor
enum DestinationPage {
    static func make(_ destination: Destination, ctx: Context) -> Obj {
        let content = W.vbox(spacing: 28)
        W.margins(content, top: 12, bottom: 32, start: 32, end: 32)
        let spinner = W.spinner()
        W.align(spinner, v: GTK_ALIGN_CENTER)
        W.expand(spinner, v: true)
        W.append(content, spinner)
        let page = W.page(destination.title, W.scroller(content))

        g_object_ref(content)
        Task { @MainActor in
            defer { g_object_unref(content) }
            do {
                let loaded = try await ctx.model.fetchPage(destination)
                W.removeAll(content)
                fill(content, with: loaded, ctx: ctx)
            } catch {
                W.removeAll(content)
                W.append(content, W.status("Couldn't open \(destination.title)", "\(error)",
                                           icon: "network-error-symbolic"))
            }
        }
        return page
    }

    private static func fill(_ content: Obj, with page: OpenedPage, ctx: Context) {
        let isArtist = page.destination.kind == .artist
        let model = ctx.model

        let text = W.vbox(spacing: 6)
        W.align(text, v: GTK_ALIGN_END)
        W.append(text, W.label(page.title, "title-1", lines: 2))
        if let subtitle = page.subtitle, !subtitle.isEmpty { W.append(text, W.label(subtitle, lines: 2)) }
        if let detail = page.detail, !detail.isEmpty { W.append(text, W.label(detail, "dim-label")) }
        let tracks = page.tracks
        if !tracks.isEmpty {
            let play = W.button("Play", "pill", "suggested-action") { model.play(tracks, from: 0) }
            let shuffle = W.button("Shuffle", "pill") { model.shuffle(tracks) }
            let buttons = W.hbox(spacing: 12, [play, shuffle])
            W.margins(buttons, top: 12)
            W.append(text, buttons)
        }
        let artwork = page.destination.id == Destination.likedSongs.id
            ? likedArtwork(size: 220)
            : Artwork.view(page.thumbnails, size: isArtist ? 180 : 220,
                           round: isArtist && model.appearance.roundArtists)
        W.append(content, W.hbox(spacing: 28, [artwork, text]))

        if !tracks.isEmpty {
            if isArtist { W.append(content, W.label("Top songs", "title-3")) }
            W.append(content, TrackList.view(tracks, ctx: ctx, artwork: page.destination.kind != .album))
        }
        for shelf in page.shelves {
            if let view = ShelfView.view(shelf, ctx: ctx) { W.append(content, view) }
        }
    }

    /// Liked music's cover: a heart, like the sidebar's row (YouTube's own is a thumbs-up).
    private static func likedArtwork(size: Int32) -> Obj {
        let heart = W.icon("emote-love-symbolic")
        gtk_image_set_pixel_size(c(heart), size * 2 / 5)
        W.expand(heart, h: true, v: true)
        let tile = W.vbox(spacing: 0, [heart])
        W.size(tile, width: size, height: size)
        W.align(tile, h: GTK_ALIGN_START, v: GTK_ALIGN_START)
        W.addClass(tile, "liked-artwork")
        return tile
    }
}
