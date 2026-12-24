//
//  Sidebar.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import YTMusicKit

/// As the macOS app has it: the search field, Home and Explore, Library, then your playlists,
/// with the main menu up top and your account at the bottom.
@MainActor
final class Sidebar {
    private(set) var page: Obj!
    private let ctx: Context
    private let select: @MainActor (Section) -> Void
    private var lists: [(list: Obj, sections: [Section])] = []
    private let playlists: Obj

    init(ctx: Context, search: @escaping @MainActor (String) -> Void,
         select: @escaping @MainActor (Section) -> Void, menu: Obj) {
        self.ctx = ctx
        self.select = select
        let model = ctx.model

        let entry = obj(gtk_search_entry_new())
        gtk_search_entry_set_placeholder_text(c(entry), "Search songs")
        on(entry, "activate") {
            let text = String(cString: gtk_editable_get_text(c(entry)))
            if !text.trimmingCharacters(in: .whitespaces).isEmpty { search(text) }
        }
        W.margins(entry, top: 0, bottom: 6, start: 12, end: 12)

        playlists = Self.list()
        let column = W.vbox(spacing: 0)
        W.append(column, entry)
        lists.append((Self.list(), Section.top))
        lists.append((Self.list(), Section.library))
        W.append(column, lists[0].list)
        W.append(column, Self.heading("Library"))
        W.append(column, lists[1].list)
        let playlistsHeading = Self.heading("Playlists")
        W.append(column, playlistsHeading)
        W.append(column, playlists)
        lists.append((playlists, []))
        for i in lists.indices { fill(i) }
        for (i, entry) in lists.enumerated() {
            on(entry.list, "row-activated") { [unowned self] (row: Obj?) in
                guard let row else { return }
                let index = Int(gtk_list_box_row_get_index(c(row)))
                let sections = lists[i].sections
                guard sections.indices.contains(index) else { return }
                highlight(sections[index])
                self.select(sections[index])
            }
        }
        bind(playlists, read: { model.sidebarPlaylists }) { [unowned self] items in
            lists[2].sections = items.compactMap(\.destination).map { Section.playlist($0) }
            fill(2, artwork: items.map(\.thumbnails))
            W.setVisible(playlistsHeading, !items.isEmpty)
        }

        // Account
        let name = W.label("", "heading")
        let detail = W.label("", "caption", "dim-label")
        let who = W.vbox(spacing: 2, [name, detail])
        W.expand(who, h: true)
        W.align(who, v: GTK_ALIGN_CENTER)
        bind(who, read: { (model.account, model.signIn.browser?.name) }) { account, browser in
            W.setText(name, account ?? "Not signed in")
            W.setText(detail, account == nil ? "Sign in from Preferences" : "Signed in with \(browser ?? "your browser")")
        }
        let avatarSlot = W.hbox()
        W.align(avatarSlot, v: GTK_ALIGN_CENTER)
        bind(avatarSlot, read: { (model.account, model.accountPhoto) }) { account, photo in
            W.removeAll(avatarSlot)
            W.append(avatarSlot, Artwork.avatar(name: account, photo: photo, size: 36))
        }
        let footer = W.hbox(spacing: 10, [avatarSlot, who])
        W.margins(footer, 12)

        let toolbar = obj(adw_toolbar_view_new())
        let header = obj(adw_header_bar_new())
        adw_header_bar_set_title_widget(c(header), adw_window_title_new("Encore", nil))
        adw_header_bar_pack_end(c(header), c(menu))
        adw_toolbar_view_add_top_bar(c(toolbar), c(header))
        adw_toolbar_view_set_content(c(toolbar), c(W.scroller(column)))
        adw_toolbar_view_add_bottom_bar(c(toolbar), c(footer))
        page = obj(adw_navigation_page_new(c(toolbar), "Encore"))
    }

    /// Mark `section`'s row as selected, and no other.
    func highlight(_ section: Section) {
        for (list, sections) in lists {
            if let i = sections.firstIndex(of: section), let row = gtk_list_box_get_row_at_index(c(list), Int32(i)) {
                gtk_list_box_select_row(c(list), row)
            } else {
                gtk_list_box_unselect_all(c(list))
            }
        }
    }

    private func fill(_ i: Int, artwork: [[Thumbnail]] = []) {
        let (list, sections) = lists[i]
        gtk_list_box_remove_all(c(list))
        for (n, section) in sections.enumerated() {
            let leading = n < artwork.count ? Artwork.view(artwork[n], size: 24) : W.icon(section.gtkIcon)
            let row = W.hbox(spacing: 12, [leading, W.label(section.title)])
            W.margins(row, top: 2, bottom: 2, start: 2, end: 2)
            gtk_list_box_append(c(list), c(row))
        }
    }

    private static func list() -> Obj {
        let l = obj(gtk_list_box_new())
        W.addClass(l, "navigation-sidebar")
        gtk_list_box_set_selection_mode(c(l), GTK_SELECTION_SINGLE)
        return l
    }

    private static func heading(_ text: String) -> Obj {
        let l = W.label(text, "heading", "dim-label")
        W.margins(l, top: 14, bottom: 2, start: 18, end: 12)
        return l
    }
}
