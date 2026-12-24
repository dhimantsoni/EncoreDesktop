//
//  Sidebar.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import Foundation
import UWP
import WinUI
import YTMusicKit

/// The macOS app's places (search, Home and Explore, Library, your playlists) as a Windows
/// navigation pane: the menu button collapses it to a rail of icons, a small accent bar marks
/// the selected row, and Settings is at the bottom, under Sign in while signed out.
@MainActor
final class Sidebar {
    let view: Grid
    var select: (Section) -> Void = { _ in }
    /// Search for this text; empty goes back to the page the search started from.
    var search: (String) -> Void = { _ in }
    var preferences: () -> Void = {}
    var signIn: () -> Void = {}

    private let ctx: Context
    private let field = AutoSuggestBox()
    private let library = W.vbox(spacing: 2)
    private let playlists = W.vbox(spacing: 2)
    private var rows: [Row] = []
    private var selected: Section?
    private var typing: Task<Void, Never>?
    /// Section headings and the lines standing in for them on the rail.
    private var headings: [(text: UIElement, line: UIElement)] = []
    private var collapsed = false
    private let searchButton: Row
    private let settingsRow: Row
    private let bottom: [Row]

    /// The strip along the window's top, level with the caption buttons.
    static let stripHeight = 48.0
    private static let width = 240.0, railWidth = 48.0, thumbnail = 20.0

    init(ctx: Context, scope: Scope) {
        self.ctx = ctx
        let model = ctx.model
        let menu = W.iconButton(Glyph.menu, tooltip: "Collapse or expand the menu") {}
        menu.width = 40
        menu.height = Row.height
        menu.padding = W.insets(0, 0, 0, 0)
        menu.cornerRadius = W.corners(4)
        menu.horizontalAlignment = .left
        menu.verticalAlignment = .center
        menu.margin = W.insets(4, 0, 0, 0)

        field.placeholderText = "Search"
        field.margin = W.insets(12, 2, 12, 8)
        let list = W.vbox(spacing: 0, [library, playlists])
        list.margin = W.insets(4, 0, 4, 8)

        // Rows call back through these, as `self` isn't ready yet.
        var onSearch: () -> Void = {}, onSignIn: () -> Void = {}, onSettings: () -> Void = {}
        searchButton = Row("Search", glyph: Glyph.search) { onSearch() }
        searchButton.view.margin = W.insets(4, 0, 4, 6)
        W.show(searchButton.view, false)
        let signInRow = Row("Sign in", glyph: Glyph.person) { onSignIn() }
        settingsRow = Row("Settings", glyph: Glyph.settings) { onSettings() }
        bottom = [signInRow, settingsRow]
        let footer = W.vbox(spacing: 2, bottom.map(\.view))
        footer.padding = W.insets(4, 4, 4, 4)
        footer.borderBrush = W.brush("DividerStrokeColorDefaultBrush")
        footer.borderThickness = W.insets(0, 1, 0, 0)

        view = W.rows([
            (.fixed(Self.stripHeight), menu), (.auto, W.vbox([field, searchButton.view])),
            (.fill, W.scroller(list)), (.auto, footer),
        ])
        view.width = Self.width

        W.onClick(menu) { [unowned self] in collapse(!collapsed) }
        onSearch = { [unowned self] in
            collapse(false)
            _ = try? field.focus(.programmatic)
        }
        onSignIn = { [unowned self] in signIn() }
        onSettings = { [unowned self] in preferences() }
        listenToField()

        Section.top.forEach { add($0, to: library) }
        library.children.append(heading("Library"))
        Section.library.forEach { add($0, to: library) }
        bind(scope, read: { model.sidebarPlaylists }) { [unowned self] items, _ in fillPlaylists(items) }
        bind(scope, read: { model.account == nil }) { signedOut, _ in W.show(signInRow.view, signedOut) }
    }

    /// Mark Settings as the open page.
    func highlightSettings() {
        highlight(nil)
        settingsRow.setSelected(true)
    }

    /// Down to a rail of icons, or back to full width.
    func collapse(_ collapse: Bool) {
        guard collapse != collapsed else { return }
        collapsed = collapse
        view.width = collapse ? Self.railWidth : Self.width
        W.show(field, !collapse)
        W.show(searchButton.view, collapse)
        for row in rows + bottom + [searchButton] { row.setCollapsed(collapse) }
        for heading in headings {
            W.show(heading.text, !collapse)
            W.show(heading.line, collapse)
        }
    }

    /// Mark `section`'s row as selected, and no other (none for a search).
    func highlight(_ section: Section?) {
        selected = section
        for row in rows { row.setSelected(row.section == section) }
        settingsRow.setSelected(false)
        if section != nil {
            typing?.cancel()
            field.text = ""
        }
    }

    // MARK: Search

    /// Searches after a short pause in typing, or at once on Enter, as the macOS app does.
    private func listenToField() {
        field.textChanged.addHandler { [unowned self] sender, args in
            guard args?.reason == .userInput else { return }
            let text = (sender?.text ?? "").trimmingCharacters(in: .whitespaces)
            MainActor.assumeIsolated {
                typing?.cancel()
                typing = Task { [unowned self] in
                    try? await Task.sleep(for: .milliseconds(300))
                    if !Task.isCancelled { self.search(text) }
                }
            }
        }
        field.querySubmitted.addHandler { [unowned self] sender, _ in
            let text = (sender?.text ?? "").trimmingCharacters(in: .whitespaces)
            MainActor.assumeIsolated {
                typing?.cancel()
                search(text)
            }
        }
    }

    // MARK: Rows

    private func add(_ section: Section, to list: StackPanel, thumbnails: [Thumbnail]? = nil) {
        let row = Row(section.title, glyph: section.fluentIcon,
                      artwork: thumbnails.map { Artwork.view($0, size: Self.thumbnail) }) { [unowned self] in
            highlight(section)
            select(section)
        }
        row.section = section
        row.setSelected(section == selected)
        row.setCollapsed(collapsed)
        switch section {
        case .liked: row.view.contextFlyout = menu(for: .likedSongs)
        case .playlist(let playlist): row.view.contextFlyout = menu(for: playlist)
        default: break
        }
        rows.append(row)
        list.children.append(row.view)
    }

    private func fillPlaylists(_ items: [SearchResult]) {
        playlists.children.clear()
        rows.removeAll { if case .playlist = $0.section { true } else { false } }
        // Library's heading stays; this one is made anew.
        headings = Array(headings.prefix(1))
        guard !items.isEmpty else { return }
        playlists.children.append(heading("Playlists"))
        for item in items {
            guard let destination = item.destination else { continue }
            add(.playlist(destination), to: playlists, thumbnails: item.thumbnails)
        }
    }

    private func heading(_ text: String) -> Grid {
        let label = W.label(text)
        label.fontWeight = FontWeight(weight: 600)
        label.margin = W.insets(12, 14, 12, 6)
        let line = Border()
        line.height = 1
        line.margin = W.insets(4, 6, 4, 6)
        line.background = W.brush("DividerStrokeColorDefaultBrush")
        W.show(label, !collapsed)
        W.show(line, collapsed)
        headings.append((label, line))
        let view = Grid()
        view.children.append(label)
        view.children.append(line)
        return view
    }

    // MARK: Playlist menu

    private func menu(for playlist: Destination) -> MenuFlyout {
        let model = ctx.model
        let menu = MenuFlyout()
        func item(_ title: String, _ action: @escaping @MainActor () async throws -> Void) {
            let item = MenuFlyoutItem()
            item.text = title
            item.click.addHandler { _, _ in
                Task { @MainActor in
                    do { try await action() } catch { model.status = "Couldn't play \(playlist.title): \(error)" }
                }
            }
            menu.items.append(item)
        }
        item("Play") {
            let tracks = try await model.fetchPage(playlist).tracks
            if !tracks.isEmpty { model.play(tracks, from: 0) }
        }
        item("Shuffle") { model.shuffle(try await model.fetchPage(playlist).tracks) }
        if playlist.id != Destination.likedSongs.id {
            item("Start radio") {
                let tracks = try await model.api.watchQueue(playlistId: playlist.id, radio: true).tracks
                if !tracks.isEmpty { model.play(tracks, from: 0) }
            }
        }
        return menu
    }
}

/// One row of the pane: an icon or small artwork, and a name. On the rail, only the icon, with
/// the name as its tooltip.
@MainActor
private final class Row {
    static let height = 36.0

    /// The page it opens; nil for Search, Sign in and Settings.
    var section: Section?
    let view: Button
    private let title: String
    private let fill = Grid()
    private let label: TextBlock
    private let bar = Border()

    init(_ title: String, glyph: String, artwork: Border? = nil, action: @escaping @MainActor () -> Void) {
        self.title = title
        label = W.label(title)
        label.verticalAlignment = .center
        label.margin = W.insets(0, 0, 8, 1)
        artwork?.verticalAlignment = .center
        artwork?.horizontalAlignment = .center
        artwork?.cornerRadius = W.corners(3)
        // The icon's column is as wide as a rail row, so icons stay put as the pane collapses.
        let content = W.columns([(.fixed(40), artwork ?? W.icon(glyph)), (.fill, label)])
        bar.width = 3
        bar.height = 16
        bar.cornerRadius = W.corners(1.5)
        bar.horizontalAlignment = .left
        bar.verticalAlignment = .center
        bar.background = W.brush("AccentFillColorDefaultBrush")
        W.fades(bar)
        fill.children.append(content)
        fill.children.append(bar)
        fill.height = Self.height
        fill.cornerRadius = W.corners(4)
        // The fill is inside the button, so hovering adds to the selection's colour.
        view = W.clickable(fill, padding: 0, name: title, action: action)
        view.horizontalAlignment = .stretch
        view.cornerRadius = W.corners(4)
        setSelected(false)
        setCollapsed(false)
    }

    func setSelected(_ selected: Bool) {
        fill.background = selected ? W.brush("SubtleFillColorSecondaryBrush") : nil
        bar.opacity = selected ? 1 : 0
        AutomationProperties.setItemStatus(view, selected ? "Selected" : "")
    }

    func setCollapsed(_ collapsed: Bool) {
        W.show(label, !collapsed)
        // Playlist names can be cut off; the rest always fit.
        var isPlaylist = false
        if case .playlist = section { isPlaylist = true }
        ToolTipService.setToolTip(view, collapsed || isPlaylist ? title : nil)
    }
}
