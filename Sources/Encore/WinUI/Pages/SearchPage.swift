//
//  SearchPage.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import WinUI
import YTMusicKit

/// Songs matching the sidebar's search field.
@MainActor
enum SearchPage {
    static func make(ctx: Context) -> PageView {
        let model = ctx.model
        let scope = Scope()
        let list = W.vbox(), message = W.vbox()
        let content = W.vbox([message, list])
        content.margin = W.pageInsets
        bind(scope, read: { model.results }) { results, inner in
            list.children.clear()
            list.children.append(TrackRow.list(results, ctx: ctx, scope: inner))
        }
        // The results so far stay while the next search runs.
        bind(scope, read: { (model.searchStatus, model.results.isEmpty) }) { value, _ in
            let (status, isEmpty) = value
            message.children.clear()
            list.opacity = status == nil || isEmpty ? 1 : 0.5
            guard let status, isEmpty else { return }
            message.children.append(status == "Searching…" ? W.spinner() : W.status(status, icon: Glyph.search))
        }
        return PageView(title: "Results for “\(model.query)”", view: W.scroller(content), scope: scope)
    }
}
