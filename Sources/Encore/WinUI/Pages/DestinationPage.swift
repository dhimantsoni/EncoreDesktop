//
//  DestinationPage.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import WinUI
import YTMusicKit

/// A playlist, album or artist: big artwork and title, Play and Shuffle, the songs, then
/// shelves such as "More from" or an artist's albums.
@MainActor
enum DestinationPage {
    static func make(_ destination: Destination, ctx: Context) -> PageView {
        let scope = Scope()
        let content = W.vbox(spacing: 28, [W.spinner()])
        // This page reaches the top of the window, under the strip with Back.
        content.margin = W.insets(32, Sidebar.stripHeight + 12, 32, 32)
        content.childrenTransitions = W.entrance()
        let wash = Border()
        wash.height = 420
        wash.verticalAlignment = .top
        wash.opacity = 0
        W.fades(wash, seconds: 0.4)
        let page = Grid()
        page.children.append(wash)
        page.children.append(content)
        Task {
            do {
                let loaded = try await ctx.model.fetchPage(destination)
                guard scope.isAlive else { return }
                content.children.clear()
                fill(content, with: loaded, ctx: ctx, scope: scope)
                if let color = await ArtworkTint.color(of: loaded.thumbnails), scope.isAlive {
                    wash.background = ArtworkTint.wash(color)
                    wash.opacity = 1
                }
            } catch {
                guard scope.isAlive else { return }
                content.children.clear()
                content.children.append(W.status("Couldn't open \(destination.title)", "\(error)", icon: Glyph.error))
            }
        }
        // The page has its own big title.
        return PageView(title: "", view: W.scroller(page), scope: scope)
    }

    /// Saves an album or playlist to the library, or takes it out again.
    private static func libraryButton(_ id: String, saved: Bool, _ model: AppModel) -> Button {
        let icon = W.icon("", size: 14), label = W.label("", .strong)
        var saved = saved, isBusy = false
        func show() {
            icon.text = saved ? "\u{E73E}" : "\u{E710}"
            label.text = saved ? "In library" : "Add to library"
        }
        show()
        let button = W.button("") {
            guard !isBusy else { return }
            isBusy = true
            // Shown at once, and put back if YouTube Music says no.
            saved.toggle()
            show()
            Task {
                do { try await model.api.setInLibrary(id, saved) } catch {
                    saved.toggle()
                    show()
                    model.status = "Couldn't change your library: \(error)"
                }
                isBusy = false
            }
        }
        button.content = W.hbox(spacing: 8, [icon, label])
        button.padding = W.insets(18, 8, 20, 9)
        AutomationProperties.setName(button, "Library")
        return button
    }

    private static func fill(_ content: StackPanel, with page: OpenedPage, ctx: Context, scope: Scope) {
        let model = ctx.model
        let isArtist = page.destination.kind == .artist

        let text = W.vbox(spacing: 6, [W.label(page.title, .title, lines: 2)])
        text.verticalAlignment = .bottom
        if let subtitle = page.subtitle, !subtitle.isEmpty { text.children.append(W.label(subtitle, lines: 2)) }
        if let detail = page.detail, !detail.isEmpty { text.children.append(W.label(detail, dim: true)) }
        let tracks = page.tracks
        if !tracks.isEmpty {
            let buttons = W.hbox(spacing: 8, [
                W.button("Play", icon: Glyph.play, accent: true) { model.play(tracks, from: 0) },
                W.button("Shuffle", icon: Glyph.shuffle) { model.shuffle(tracks) },
            ])
            if model.account != nil, let id = page.playlistId, let saved = page.inLibrary {
                buttons.children.append(libraryButton(id, saved: saved, model))
            }
            buttons.margin = W.insets(0, 12, 0, 0)
            text.children.append(buttons)
        }
        let artwork = page.destination.id == Destination.likedSongs.id
            ? Artwork.tile(Glyph.heart, size: 220)
            : Artwork.view(page.thumbnails, size: isArtist ? 180 : 220, round: isArtist && model.appearance.roundArtists)
        content.children.append(W.columns(spacing: 28, [(.auto, artwork), (.fill, text)]))

        if !tracks.isEmpty {
            if isArtist { content.children.append(W.label("Top songs", .section)) }
            content.children.append(TrackRow.list(tracks, ctx: ctx, scope: scope,
                                                  numbered: page.destination.kind == .album))
        }
        for shelf in page.shelves {
            if let view = ShelfView.view(shelf, ctx: ctx, scope: scope) { content.children.append(view) }
        }
    }
}
