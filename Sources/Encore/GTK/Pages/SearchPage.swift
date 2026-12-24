//
//  SearchPage.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import YTMusicKit

/// Songs matching the sidebar's search field.
@MainActor
enum SearchPage {
    static func make(ctx: Context) -> Obj {
        let model = ctx.model
        let content = W.vbox(spacing: 16)
        W.margins(content, top: 12, bottom: 32, start: 32, end: 32)
        let page = W.page("Search", W.scroller(content))
        bind(content, read: { (model.results, model.searchStatus) }) { results, status in
            W.removeAll(content)
            if let status {
                W.append(content, W.status(status, icon: "system-search-symbolic"))
            } else {
                W.append(content, TrackList.view(results, ctx: ctx))
            }
        }
        return page
    }
}
