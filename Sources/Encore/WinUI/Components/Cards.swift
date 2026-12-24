//
//  Cards.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import UWP
import WindowsFoundation
import WinUI
import YTMusicKit

/// An album, playlist, artist or song as a card: artwork, title, and the line under it.
@MainActor
enum Card {
    static let padding = 8.0

    static func view(_ item: SearchResult, ctx: Context, action: @escaping @MainActor () -> Void) -> Button {
        let look = ctx.model.appearance
        let size = look.cardSize.points
        let round = look.roundArtists && item.isArtist
        let title = W.label(item.title, .strong, lines: 2)
        title.width = size
        // Pointing at a card darkens its artwork and offers to play it. The play button isn't a
        // tab stop, and takes clicks only while it shows.
        let play = Button()
        play.content = W.icon(Glyph.play, size: 16)
        if let style = W.resource("AccentButtonStyle") as? Style { play.style = style }
        play.width = 44
        play.height = 44
        play.padding = W.insets(0, 0, 0, 0)
        play.cornerRadius = W.corners(22)
        play.isTabStop = false
        play.horizontalAlignment = round ? .center : .right
        play.verticalAlignment = round ? .center : .bottom
        play.margin = round ? W.insets(0, 0, 0, 0) : W.insets(0, 0, 10, 10)
        AutomationProperties.setName(play, "Play \(item.title)")
        W.onClick(play) {
            if item.track == nil, let destination = item.destination { ctx.play(destination) } else { action() }
        }
        let (artwork, veil) = Artwork.veiled(Artwork.view(item.thumbnails, size: size, round: round), play)
        veil.isHitTestVisible = false

        let content = W.vbox(spacing: 6, [artwork, title])
        if let subtitle = item.subtitle, !subtitle.isEmpty {
            let line = W.label(subtitle, .caption, dim: true)
            line.width = size
            line.textAlignment = round ? .center : .left
            content.children.append(line)
        }
        if round { title.textAlignment = .center }
        let card = W.clickable(content, padding: padding, name: item.title, action: action)
        card.verticalAlignment = .top
        W.onHover(card) { over in
            veil.opacity = over ? 1 : 0
            veil.isHitTestVisible = over
        }
        return card
    }
}

/// Cards in as many columns as fit, moving as the window resizes.
@MainActor
final class CardGrid {
    let view = Grid()
    private let cellWidth: Double
    private var columns = 0

    init(look: Appearance) {
        let spacing = Double(look.density.spacing)
        cellWidth = look.cardSize.points + 2 * Card.padding + spacing
        view.columnSpacing = spacing
        view.rowSpacing = spacing
        // The artwork lines up with the page's title; the highlight around it reaches past.
        view.margin = W.insets(-Card.padding, 0, -Card.padding, 0)
        view.sizeChanged.addHandler { [weak self] _, args in
            guard let width = args?.newSize.width else { return }
            MainActor.assumeIsolated { self?.arrange(width: Double(width)) }
        }
    }

    func append(_ card: FrameworkElement) {
        place(card, at: view.children.count)
        view.children.append(card)
    }

    private func arrange(width: Double) {
        let fitting = max(1, Int((width + view.columnSpacing) / cellWidth))
        guard fitting != columns else { return }
        columns = fitting
        view.columnDefinitions.clear()
        for _ in 0..<fitting {
            let column = ColumnDefinition()
            column.width = W.Track.auto.length
            view.columnDefinitions.append(column)
        }
        for i in 0..<view.children.count {
            if let card = view.children[i] as? FrameworkElement { place(card, at: i) }
        }
    }

    private func place(_ card: FrameworkElement, at index: Int) {
        let columns = max(columns, 1)
        while view.rowDefinitions.count <= index / columns {
            let row = RowDefinition()
            row.height = W.Track.auto.length
            view.rowDefinitions.append(row)
        }
        Grid.setRow(card, Int32(index / columns))
        Grid.setColumn(card, Int32(index % columns))
    }
}

/// A titled carousel: cards side by side, or for song shelves (Quick picks, Listen again)
/// columns of four song rows, as music.youtube.com shows them.
@MainActor
enum ShelfView {
    static func view(_ shelf: Shelf, ctx: Context, scope: Scope) -> UIElement? {
        // Shelves of category buttons (Explore's Moods & genres) have no cards yet.
        guard !shelf.items.isEmpty else { return nil }
        let look = ctx.model.appearance
        let heading = W.vbox(spacing: 2)
        if let strapline = shelf.strapline, !strapline.isEmpty {
            heading.children.append(W.label(strapline, .caption, dim: true))
        }
        heading.children.append(W.label(shelf.title, .section))

        var inset = Card.padding
        let strip = W.hbox(spacing: Double(look.density.spacing))
        if shelf.isSongList && look.songShelves == .rows {
            inset = TrackRow.padding
            for start in stride(from: 0, to: shelf.items.count, by: 4) {
                let column = W.vbox(spacing: 4)
                for item in shelf.items[start..<min(start + 4, shelf.items.count)] {
                    guard let track = item.track else { continue }
                    let row = TrackRow.view(track, ctx: ctx, scope: scope) { ctx.activate(item, among: shelf.items) }
                    row.width = 340
                    column.children.append(row)
                }
                strip.children.append(column)
            }
        } else {
            for item in shelf.items {
                strip.children.append(Card.view(item, ctx: ctx) { ctx.activate(item, among: shelf.items) })
            }
        }
        let scroller = W.strip(strip)
        // The artwork lines up with the heading; the highlight around it reaches past.
        scroller.margin = W.insets(-inset, 0, -inset, 0)
        let arrows = arrows(for: scroller, scope: scope)
        arrows.verticalAlignment = .bottom
        return W.vbox(spacing: 8, [W.columns([(.fill, heading), (.auto, arrows)]), scroller])
    }

    /// ‹ › page the shelf a screenful sideways, each dimmed at its end; hidden when all of it fits.
    private static func arrows(for scroller: ScrollViewer, scope: Scope) -> StackPanel {
        scope.keep(scroller)
        func arrow(_ glyph: String, _ name: String, _ direction: Double) -> Button {
            W.iconButton(glyph, tooltip: name, size: 12) { [weak scroller] in
                guard let scroller else { return }
                let offset = scroller.horizontalOffset + direction * scroller.viewportWidth * 0.9
                _ = try? scroller.changeView(min(max(offset, 0), scroller.scrollableWidth), nil, nil)
            }
        }
        let back = arrow(Glyph.left, "Previous", -1), forward = arrow(Glyph.right, "More", 1)
        let arrows = W.hbox(spacing: 2, [back, forward])
        arrows.opacity = 0
        W.fades(arrows)
        let update: @MainActor (ScrollViewer?) -> Void = { scroller in
            guard let scroller else { return }
            arrows.opacity = scroller.scrollableWidth > 1 ? 1 : 0
            back.isEnabled = scroller.horizontalOffset > 1
            forward.isEnabled = scroller.horizontalOffset < scroller.scrollableWidth - 1
        }
        scroller.viewChanged.addHandler { sender, _ in
            MainActor.assumeIsolated { update(sender as? ScrollViewer) }
        }
        scroller.sizeChanged.addHandler { sender, _ in
            MainActor.assumeIsolated { update(sender as? ScrollViewer) }
        }
        return arrows
    }
}
