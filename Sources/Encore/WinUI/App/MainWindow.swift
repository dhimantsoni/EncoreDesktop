//
//  MainWindow.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import Foundation
import UWP
import WindowsFoundation
import WinUI
import YTMusicKit

/// A page on screen: what it shows, and the scope its bindings live in.
@MainActor
struct PageView {
    let title: String
    let view: FrameworkElement
    let scope: Scope
}

/// The window: the sidebar beside the pages and lyrics, the player bar along the bottom. As on
/// the Mac there's no title bar strip: the sidebar and pages run to the top of the window.
@MainActor
final class MainWindow {
    private let window = Window()
    private let ctx: Context
    private let scope = Scope()
    private let sidebar: Sidebar
    private let title = W.label("", .title)
    private let holder = Border()
    private let backButton = W.iconButton(Glyph.back, tooltip: "Back") {}
    private let media: MediaControls

    /// Behind the strip once a page has scrolled under it, so Back stays clear of the songs.
    private let stripFill = Border()

    /// The sidebar page, then whatever was opened on top of it.
    private var pages: [PageView] = []
    /// Home and Explore stay built, so going back to them keeps their place.
    private var kept: [Section: PageView] = [:]
    /// The sidebar page to return to when a search is cleared.
    private var lastSection = Section.home

    init() {
        let model = AppModel()
        ctx = Context(model: model)
        sidebar = Sidebar(ctx: ctx, scope: scope)
        media = MediaControls(model: model, scope: scope)

        // Level with the caption buttons: Back. The rest of the strip drags the window.
        W.show(backButton, false)
        let dragArea = Grid()
        dragArea.background = SolidColorBrush(Color(a: 0, r: 0, g: 0, b: 0))
        let strip = W.columns(spacing: 4, [(.auto, backButton), (.fill, dragArea)])
        strip.padding = W.insets(8, 6, 0, 6)
        stripFill.background = W.brush("SolidBackgroundFillColorTertiaryBrush")
        stripFill.opacity = 0
        W.fades(stripFill)

        title.margin = W.insets(32, 0, 32, 8)
        holder.childTransitions = W.entrance()
        // Pages with their own header fill the whole height, so the strip lies over them.
        let content = W.rows([(.fixed(Sidebar.stripHeight), Border()), (.auto, title), (.fill, holder)])
        content.children.append(stripFill)
        content.children.append(strip)
        let notice = PlayerBar.notice(model, scope)
        Grid.setRowSpan(notice, 3)
        content.children.append(notice)
        let lyrics = LyricsPanel(ctx: ctx, scope: scope)
        let body = W.columns([(.fill, content), (.auto, lyrics.view)])
        bind(scope, read: { model.showLyrics }) { show, _ in W.show(lyrics.view, show) }
        // Mica shows through the sidebar; the pages sit on a more solid layer.
        body.background = W.brush("LayerFillColorDefaultBrush")
        let split = W.columns([(.auto, sidebar.view), (.fill, body)])

        let root = W.rows([(.fill, split), (.auto, PlayerBar.make(ctx: ctx, scope: scope))])
        window.title = "Encore"
        if let app = Bundle.main.executableURL {
            let icon = app.deletingLastPathComponent().appendingPathComponent("Encore.ico").path
            try? window.appWindow.setIcon(icon.replacingOccurrences(of: "/", with: "\\"))
        }
        window.systemBackdrop = MicaBackdrop()
        window.content = root
        window.extendsContentIntoTitleBar = true
        try? window.setTitleBar(dragArea)
        W.resize(window, width: 1280, height: 820)

        ctx.open = { [unowned self] in open($0) }
        sidebar.select = { [unowned self] in show($0) }

        W.onClick(backButton) { [unowned self] in back() }
        sidebar.search = { [unowned self] text in
            guard !text.isEmpty else {
                sidebar.highlight(lastSection)
                return show(lastSection)
            }
            model.query = text
            sidebar.highlight(nil)
            show(.search)
            Task { await model.search() }
        }
        ctx.signIn = { WebSignIn.open(model: model) }
        sidebar.signIn = ctx.signIn
        sidebar.preferences = { [unowned self] in
            sidebar.highlightSettings()
            show(Preferences.make(ctx: ctx))
        }
        // As Windows' own apps do, the pane becomes a rail when the window gets narrow.
        var wasNarrow = false
        root.sizeChanged.addHandler { [unowned self] _, args in
            guard let width = args?.newSize.width else { return }
            MainActor.assumeIsolated {
                let isNarrow = width < 1008
                guard isNarrow != wasNarrow else { return }
                wasNarrow = isNarrow
                sidebar.collapse(isNarrow)
            }
        }

        try? window.activate()
        sidebar.highlight(.home)
        show(.home)
        WebSignIn.restore(in: root, model: model)
    }

    /// Go to a sidebar page, closing anything opened on top of the current one.
    private func show(_ section: Section) {
        if section != .search { lastSection = section }
        show(page(for: section))
    }

    private func show(_ page: PageView) {
        let keptScopes = kept.values.map(\.scope)
        for page in pages where !keptScopes.contains(where: { $0 === page.scope }) { page.scope.end() }
        pages = [page]
        watchScrolling(page)
        refresh()
    }

    /// Fill in the strip as a page that reaches under it scrolls. (Home and Explore stay below
    /// it, and come back here, so they're left out.)
    private func watchScrolling(_ page: PageView) {
        guard page.title.isEmpty, let scroller = page.view as? ScrollViewer else { return }
        scroller.viewChanged.addHandler { [stripFill] sender, _ in
            guard let offset = (sender as? ScrollViewer)?.verticalOffset else { return }
            MainActor.assumeIsolated { stripFill.opacity = offset > 40 ? 1 : 0 }
        }
    }

    private func open(_ destination: Destination) {
        let page = DestinationPage.make(destination, ctx: ctx)
        watchScrolling(page)
        pages.append(page)
        refresh()
    }

    private func back() {
        guard pages.count > 1 else { return }
        pages.removeLast().scope.end()
        refresh()
    }

    private func refresh() {
        guard let page = pages.last else { return }
        title.text = page.title
        W.show(title, !page.title.isEmpty)
        let offset = (page.view as? ScrollViewer)?.verticalOffset ?? 0
        stripFill.opacity = page.title.isEmpty && offset > 40 ? 1 : 0
        Grid.setRow(holder, page.title.isEmpty ? 0 : 2)
        Grid.setRowSpan(holder, page.title.isEmpty ? 3 : 1)
        holder.child = page.view
        W.show(backButton, pages.count > 1)
    }

    private func page(for section: Section) -> PageView {
        let model = ctx.model
        switch section {
        case .home, .explore:
            if let page = kept[section] { return page }
            let source = section == .home
                ? FeedPage.Source(feed: { model.home }, error: { model.homeError },
                                  loadingMore: { model.loadingMoreHome },
                                  load: { await model.loadHome() },
                                  loadMore: { await model.loadMoreHome() },
                                  select: { await model.select($0) })
                : FeedPage.Source(feed: { model.explore }, error: { model.exploreError },
                                  load: { await model.loadExplore() })
            let page = FeedPage.make(section.title, ctx: ctx, source: source)
            kept[section] = page
            return page
        case .recentlyAdded, .artists, .albums, .songs:
            return LibraryPage.make(section.librarySection!, title: section.title, ctx: ctx)
        case .liked: return DestinationPage.make(.likedSongs, ctx: ctx)
        case .playlist(let destination): return DestinationPage.make(destination, ctx: ctx)
        case .history: return HistoryPage.make(ctx: ctx)
        case .search: return SearchPage.make(ctx: ctx)
        }
    }
}
