//
//  FeedPage.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import YTMusicKit

/// Home and Explore: mood chips, then shelves, more loading as you scroll.
@MainActor
final class FeedPage {
    struct Source {
        var feed: @MainActor () -> Feed?
        var error: @MainActor () -> String?
        var loadingMore: @MainActor () -> Bool = { false }
        var load: @MainActor () async -> Void
        var loadMore: (@MainActor () async -> Void)?
        var select: (@MainActor (Chip) async -> Void)?
    }

    let page: Obj
    private let ctx: Context
    private let source: Source
    private let chips = W.hbox(spacing: 8)
    private let shelves = W.vbox(spacing: 32)
    private let message = W.label("", "dim-label", lines: 3)
    private let spinner = W.spinner()

    // What's on screen, so new pages of shelves are appended rather than rebuilt.
    private var shownChips = ""
    private var shownFirstShelf: String?
    private var shownCount = 0
    private var shownLook: Appearance?

    init(_ title: String, ctx: Context, source: Source) {
        self.ctx = ctx
        self.source = source
        let column = W.vbox(spacing: 24, [W.scroller(chips, vertical: false), shelves, message, spinner])
        W.margins(column, top: 12, bottom: 32, start: 32, end: 32)
        let scroller = W.scroller(column)
        page = W.page(title, scroller)

        let model = ctx.model
        bind(column, read: { (source.feed(), source.error(), source.loadingMore(), model.appearance) }) {
            [unowned self] feed, error, loadingMore, look in
            show(feed, error: error, loadingMore: loadingMore, look: look)
        }
        if let loadMore = source.loadMore {
            infiniteScroll(scroller) {
                guard source.feed()?.continuation != nil, !source.loadingMore() else { return }
                Task { await loadMore() }
            }
        }
        if source.feed() == nil { Task { await source.load() } }
    }

    private func show(_ feed: Feed?, error: String?, loadingMore: Bool, look: Appearance) {
        W.setVisible(spinner, (feed == nil && error == nil) || loadingMore)
        W.setText(message, error ?? "")
        W.setVisible(message, error != nil)
        guard let feed else {
            W.removeAll(shelves)
            shownCount = 0
            return
        }

        let chipKey = feed.chips.map { "\($0.title)\($0.isSelected)" }.joined(separator: "|")
        if chipKey != shownChips {
            shownChips = chipKey
            W.removeAll(chips)
            for chip in feed.chips {
                let button = W.button(chip.title, "chip") { [source] in
                    Task { await source.select?(chip) }
                }
                W.setClass(button, "selected", chip.isSelected)
                W.append(chips, button)
            }
        }
        W.setVisible(chips, !feed.chips.isEmpty)

        // A new feed (another chip), or a new look: start over.
        if feed.shelves.first?.id != shownFirstShelf || look != shownLook || feed.shelves.count < shownCount {
            W.removeAll(shelves)
            shownCount = 0
            shownFirstShelf = feed.shelves.first?.id
            shownLook = look
        }
        for shelf in feed.shelves.dropFirst(shownCount) {
            if let view = ShelfView.view(shelf, ctx: ctx) { W.append(shelves, view) }
        }
        shownCount = feed.shelves.count
    }
}
