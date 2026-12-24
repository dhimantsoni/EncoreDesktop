//
//  LibraryPage.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import WinUI
import YTMusicKit

/// Recently added, Artists, Albums and Songs from your library, more loading as you scroll.
@MainActor
enum LibraryPage {
    @MainActor
    private final class Shown {
        var count = 0
        var grid: CardGrid?
        var list: StackPanel?
    }

    static func make(_ section: LibrarySection, title: String, ctx: Context) -> PageView {
        let model = ctx.model
        let scope = Scope()
        let content = W.vbox(spacing: 16)
        let spinner = W.spinner()
        let column = W.vbox(spacing: 16, [content, spinner])
        column.margin = W.pageInsets
        let shown = Shown()

        func reset() {
            content.children.clear()
            shown.count = 0
            shown.grid = nil
            shown.list = nil
        }

        func append(_ items: [SearchResult]) {
            if items.count < shown.count { reset() }
            for item in items.dropFirst(shown.count) {
                if section == .songs {
                    guard let track = item.track else { continue }
                    let list = shown.list ?? TrackRow.list([], ctx: ctx, scope: scope)
                    if shown.list == nil { shown.list = list; content.children.append(list) }
                    list.children.append(TrackRow.view(track, ctx: ctx, scope: scope) {
                        ctx.activate(item, among: model.library)
                    })
                } else {
                    let grid = shown.grid ?? CardGrid(look: model.appearance)
                    if shown.grid == nil { shown.grid = grid; content.children.append(grid.view) }
                    grid.append(Card.view(item, ctx: ctx) { ctx.activate(item, among: items) })
                }
            }
            shown.count = items.count
        }

        // Loads now if you're signed in, or once you sign in.
        bind(scope, read: { model.account }) { _, _ in Task { await model.loadLibrary(section) } }
        bind(scope, read: {
            (model.account, model.librarySection, model.library, model.libraryError, model.libraryLoading)
        }) { value, _ in
            let (account, current, items, error, loading) = value
            W.show(spinner, loading)
            if account == nil {
                reset()
                content.children.append(W.status("Sign in to see your library",
                                                 "Your playlists, songs, albums and artists from YouTube Music.",
                                                 icon: Glyph.person, button: ("Sign in", { ctx.signIn() })))
            } else if let error {
                reset()
                content.children.append(W.status(error, icon: Glyph.error, button: ("Try again", {
                    Task { await model.loadLibrary(section) }
                })))
            } else if current == section {
                if shown.count == 0 { reset() }
                append(items)
                if items.isEmpty && !loading {
                    content.children.append(W.status("No \(noun(section)) yet",
                                                     "What you save in YouTube Music shows up here.",
                                                     icon: Glyph.music))
                }
            }
        }
        func noun(_ section: LibrarySection) -> String {
            switch section {
            case .artists: "artists"
            case .albums: "albums"
            case .songs: "songs"
            default: "music"
            }
        }
        let view = W.scroller(column) {
            guard model.librarySection == section, model.libraryContinuation != nil, !model.libraryLoading
            else { return }
            Task { await model.loadMoreLibrary() }
        }
        return PageView(title: title, view: view, scope: scope)
    }
}
