//
//  FeedPage.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import WinUI
import YTMusicKit

/// Home and Explore: mood chips, then shelves, more loading as you scroll.
@MainActor
enum FeedPage {
    struct Source {
        var feed: @MainActor () -> Feed?
        var error: @MainActor () -> String?
        var loadingMore: @MainActor () -> Bool = { false }
        var load: @MainActor () async -> Void
        var loadMore: (@MainActor () async -> Void)?
        var select: (@MainActor (Chip) async -> Void)?
    }

    /// What's on screen, so new pages of shelves are appended rather than rebuilt.
    @MainActor
    private final class Shown {
        var chips: [Chip] = []
        var firstShelf: String?
        var count = 0
        var look: Appearance?
        var scope: Scope?
    }

    static func make(_ title: String, ctx: Context, source: Source) -> PageView {
        let model = ctx.model
        let scope = Scope()
        let chips = W.hbox(spacing: 8)
        let chipStrip = W.strip(chips)
        let shelves = W.vbox(spacing: 32)
        shelves.childrenTransitions = W.entrance()
        let message = Border()
        let spinner = W.spinner()
        let column = W.vbox(spacing: 20, [chipStrip, shelves, message, spinner])
        column.margin = W.pageInsets
        let shown = Shown()

        func clear() {
            shelves.children.clear()
            shown.scope?.end()
            shown.scope = scope.child()
            shown.count = 0
        }

        bind(scope, read: { (source.feed(), source.error(), source.loadingMore(), model.appearance) }) { value, _ in
            let (feed, error, loadingMore, look) = value
            W.show(spinner, (feed == nil && error == nil) || loadingMore)
            message.child = error.map {
                W.status($0, icon: Glyph.error, button: ("Try again", { Task { await source.load() } }))
            }
            W.show(chipStrip, !(feed?.chips.isEmpty ?? true))
            guard let feed else { return clear() }

            if feed.chips != shown.chips {
                shown.chips = feed.chips
                chips.children.clear()
                for chip in feed.chips {
                    let button = W.button(chip.title, accent: chip.isSelected) {
                        Task { await source.select?(chip) }
                    }
                    button.cornerRadius = W.corners(16)
                    button.padding = W.insets(14, 5, 14, 7)
                    chips.children.append(button)
                }
            }
            // A new feed (another chip), or a new look: start over.
            if feed.shelves.first?.id != shown.firstShelf || look != shown.look || feed.shelves.count < shown.count {
                clear()
                shown.firstShelf = feed.shelves.first?.id
                shown.look = look
            }
            let shelfScope = shown.scope ?? scope
            for shelf in feed.shelves.dropFirst(shown.count) {
                if let view = ShelfView.view(shelf, ctx: ctx, scope: shelfScope) { shelves.children.append(view) }
            }
            shown.count = feed.shelves.count
        }
        let view = W.scroller(column) {
            guard let loadMore = source.loadMore, source.feed()?.continuation != nil, !source.loadingMore()
            else { return }
            Task { await loadMore() }
        }
        if source.feed() == nil { Task { await source.load() } }
        return PageView(title: title, view: view, scope: scope)
    }
}
