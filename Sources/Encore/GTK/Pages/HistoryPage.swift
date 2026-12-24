//
//  HistoryPage.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import YTMusicKit

/// What you've played, by day.
@MainActor
enum HistoryPage {
    static func make(ctx: Context) -> Obj {
        let model = ctx.model
        let content = W.vbox(spacing: 24)
        W.margins(content, top: 12, bottom: 32, start: 32, end: 32)
        let page = W.page("History", W.scroller(content))
        bind(content, read: { (model.account, model.history, model.historyError) }) { account, history, error in
            W.removeAll(content)
            if account == nil {
                W.append(content, W.status("Sign in to see your history", icon: "system-users-symbolic"))
            } else if let error {
                W.append(content, W.status(error, icon: "network-error-symbolic"))
            } else if let history {
                for day in history where !day.tracks.isEmpty {
                    W.append(content, W.vbox(spacing: 8, [W.label(day.title, "title-4"),
                                                          TrackList.view(day.tracks, ctx: ctx)]))
                }
            } else {
                W.append(content, W.spinner())
            }
        }
        Task { await model.loadHistory() }
        return page
    }
}
