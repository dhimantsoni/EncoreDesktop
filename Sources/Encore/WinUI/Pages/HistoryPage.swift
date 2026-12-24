//
//  HistoryPage.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import WinUI
import YTMusicKit

/// What you've played, by day.
@MainActor
enum HistoryPage {
    static func make(ctx: Context) -> PageView {
        let model = ctx.model
        let scope = Scope()
        let content = W.vbox(spacing: 24)
        content.margin = W.pageInsets
        bind(scope, read: { (model.account, model.history, model.historyError) }) { value, inner in
            let (account, history, error) = value
            content.children.clear()
            if account == nil {
                content.children.append(W.status("Sign in to see your history", "The songs you've played on YouTube Music.",
                                                 icon: Glyph.person, button: ("Sign in", { ctx.signIn() })))
            } else if let error {
                content.children.append(W.status(error, icon: Glyph.error, button: ("Try again", {
                    Task { await model.loadHistory() }
                })))
            } else if let history {
                for day in history where !day.tracks.isEmpty {
                    content.children.append(W.vbox(spacing: 8, [
                        W.label(day.title, .section), TrackRow.list(day.tracks, ctx: ctx, scope: inner),
                    ]))
                }
            } else {
                content.children.append(W.spinner())
            }
        }
        bind(scope, read: { model.account }) { _, _ in Task { await model.loadHistory() } }
        return PageView(title: "History", view: W.scroller(content), scope: scope)
    }
}
