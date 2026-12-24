//
//  MainWindow.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import YTMusicKit

/// The window: sidebar beside a stack of pages, the player bar along the bottom.
@MainActor
final class MainWindow {
    let window: Obj
    private let ctx: Context
    private let pages = obj(adw_navigation_view_new())
    private var sidebar: Sidebar!

    /// Home and Explore stay built, so going back to them keeps their place.
    private var kept: [Section: FeedPage] = [:]
    private var library: LibraryPage?
    private var lyrics: LyricsPanel!

    init(app: Obj) {
        let model = AppModel()
        ctx = Context(model: model)
        window = obj(adw_application_window_new(c(app)))
        gtk_window_set_title(c(window), "Encore")
        gtk_window_set_default_size(c(window), 1280, 820)

        ctx.open = { [unowned self] destination in
            adw_navigation_view_push(c(pages), c(DestinationPage.make(destination, ctx: ctx)))
        }
        sidebar = Sidebar(ctx: ctx, search: { [unowned self] text in
            model.query = text
            sidebar.highlight(.search)
            show(.search)
            Task { await model.search() }
        }, select: { [unowned self] in show($0) }, menu: MainMenu.make(app: app, window: window, ctx: ctx))

        let split = obj(adw_navigation_split_view_new())
        adw_navigation_split_view_set_sidebar(c(split), c(sidebar.page))
        adw_navigation_split_view_set_content(c(split), adw_navigation_page_new(c(pages), "Encore"))
        adw_navigation_split_view_set_min_sidebar_width(c(split), 240)
        adw_navigation_split_view_set_max_sidebar_width(c(split), 300)

        // Lyrics slide in beside the pages.
        lyrics = LyricsPanel(ctx: ctx)
        let lyricsRevealer = obj(gtk_revealer_new())
        gtk_revealer_set_transition_type(c(lyricsRevealer), GTK_REVEALER_TRANSITION_TYPE_SLIDE_LEFT)
        gtk_revealer_set_child(c(lyricsRevealer), c(lyrics.view))
        bind(lyricsRevealer, read: { model.showLyrics }) { show in
            gtk_revealer_set_reveal_child(c(lyricsRevealer), gbool(show))
        }
        W.expand(split, h: true)
        let body = W.hbox(spacing: 0, [split, lyricsRevealer])

        let toolbar = obj(adw_toolbar_view_new())
        adw_toolbar_view_set_content(c(toolbar), c(body))
        adw_toolbar_view_add_bottom_bar(c(toolbar), c(PlayerBar.make(ctx: ctx)))
        adw_toolbar_view_set_bottom_bar_style(c(toolbar), ADW_TOOLBAR_RAISED_BORDER)
        adw_application_window_set_content(c(window), c(toolbar))

        gtk_window_present(c(window))
        MPRIS.start(app: app, window: window, model: model)
        Artwork.scale = gtk_widget_get_scale_factor(c(window))
        sidebar.highlight(.home)
        show(.home)
    }

    /// Go to a sidebar page, closing anything opened on top of the current one.
    func show(_ section: Section) {
        let model = ctx.model
        let page: Obj
        switch section {
        case .home, .explore:
            if kept[section] == nil {
                let source = section == .home
                    ? FeedPage.Source(feed: { model.home }, error: { model.homeError },
                                      loadingMore: { model.loadingMoreHome },
                                      load: { await model.loadHome() },
                                      loadMore: { await model.loadMoreHome() },
                                      select: { await model.select($0) })
                    : FeedPage.Source(feed: { model.explore }, error: { model.exploreError },
                                      load: { await model.loadExplore() })
                let feed = FeedPage(section.title, ctx: ctx, source: source)
                g_object_ref_sink(feed.page)
                kept[section] = feed
            }
            page = kept[section]!.page
        case .recentlyAdded, .artists, .albums, .songs:
            let library = LibraryPage(section.librarySection!, title: section.title, ctx: ctx)
            self.library = library
            page = library.page
        case .liked:
            page = DestinationPage.make(.likedSongs, ctx: ctx)
        case .playlist(let destination):
            page = DestinationPage.make(destination, ctx: ctx)
        case .history:
            page = HistoryPage.make(ctx: ctx)
        case .search:
            page = SearchPage.make(ctx: ctx)
        }
        var stack: [UnsafeMutablePointer<AdwNavigationPage>?] = [c(page)]
        adw_navigation_view_replace(c(pages), &stack, 1)
    }
}
