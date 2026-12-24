//
//  InfiniteScroll.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw

/// Call `loadMore` as the scroller nears its end, and while the content is too short to
/// scroll at all, so long pages keep filling as you scroll (no "Show more" buttons).
@MainActor
func infiniteScroll(_ scroller: Obj, loadMore: @escaping @MainActor () -> Void) {
    let adjustment = obj(gtk_scrolled_window_get_vadjustment(c(scroller)))
    let check = {
        let value = gtk_adjustment_get_value(c(adjustment))
        let page = gtk_adjustment_get_page_size(c(adjustment))
        let upper = gtk_adjustment_get_upper(c(adjustment))
        // Within a screenful of the end.
        if page > 0, value + page >= upper - max(page, 400) { loadMore() }
    }
    on(adjustment, "value-changed", check)
    // Content added or the window resized.
    on(adjustment, "changed", check)
}
