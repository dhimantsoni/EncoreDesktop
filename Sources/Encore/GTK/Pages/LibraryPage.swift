//
//  LibraryPage.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import YTMusicKit

/// Recently added, Artists, Albums and Songs from your library, more loading as you scroll.
@MainActor
final class LibraryPage {
    let page: Obj
    private let ctx: Context
    private let section: LibrarySection
    private let content = W.vbox(spacing: 16)
    private let spinner = W.spinner()
    private var shownCount = 0
    private var grid: Obj?
    private var list: Obj?

    init(_ section: LibrarySection, title: String, ctx: Context) {
        self.ctx = ctx
        self.section = section
        let column = W.vbox(spacing: 16, [content, spinner])
        W.margins(column, top: 12, bottom: 32, start: 32, end: 32)
        let scroller = W.scroller(column)
        page = W.page(title, scroller)

        let model = ctx.model
        bind(column, read: {
            (model.account, model.librarySection, model.library, model.libraryError, model.libraryLoading)
        }) { [unowned self] account, current, items, error, loading in
            W.setVisible(spinner, loading)
            guard account != nil else {
                reset()
                W.append(content, W.status("Sign in to see your library",
                                           "Sign in from Preferences with the browser you use for YouTube Music.",
                                           icon: "system-users-symbolic"))
                return
            }
            guard current == section else { return }
            if let error {
                reset()
                W.append(content, W.status(error, icon: "network-error-symbolic"))
                return
            }
            show(items)
        }
        infiniteScroll(scroller) {
            guard model.librarySection == section, model.libraryContinuation != nil, !model.libraryLoading
            else { return }
            Task { await model.loadMoreLibrary() }
        }
        Task { await model.loadLibrary(section) }
        // Signing in later loads it then.
        bind(page, read: { model.account }) { account in
            if account != nil, model.library.isEmpty, !model.libraryLoading {
                Task { await model.loadLibrary(section) }
            }
        }
    }

    private func reset() {
        W.removeAll(content)
        shownCount = 0
        grid = nil
        list = nil
    }

    private func show(_ items: [SearchResult]) {
        if items.count < shownCount { reset() }
        let new = items.dropFirst(shownCount)
        guard !new.isEmpty else { return }
        let look = ctx.model.appearance
        if section == .songs {
            let tracks = items.compactMap(\.track)
            if list == nil {
                let l = TrackList.view([], ctx: ctx)
                W.append(content, l)
                list = l
            }
            let skipped = items.prefix(shownCount).compactMap(\.track).count
            TrackList.append(tracks.dropFirst(skipped), from: skipped, to: list!, all: tracks, ctx: ctx)
        } else {
            if grid == nil {
                let g = obj(gtk_flow_box_new())
                gtk_flow_box_set_selection_mode(c(g), GTK_SELECTION_NONE)
                gtk_flow_box_set_column_spacing(c(g), UInt32(look.density.spacing))
                gtk_flow_box_set_row_spacing(c(g), UInt32(look.density.spacing))
                gtk_flow_box_set_max_children_per_line(c(g), 30)
                gtk_flow_box_set_homogeneous(c(g), 1)
                W.append(content, g)
                grid = g
            }
            for item in new {
                gtk_flow_box_append(c(grid!), c(Card.view(item, look: look) { [ctx] in
                    ctx.activate(item, among: items)
                }))
            }
        }
        shownCount = items.count
    }
}
