//
//  LyricsPanel.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import Foundation
import WindowsFoundation
import WinUI
import YTMusicKit

/// The playing song's lyrics beside the pages. Timed lyrics follow the song: the line being
/// sung lights up and scrolls into view, and clicking a line jumps there.
@MainActor
final class LyricsPanel {
    let view: FrameworkElement
    private let model: AppModel
    private let content = W.vbox(spacing: 4)
    private let scroller: ScrollViewer
    private var lines: [Button] = []
    private var current: Int?

    init(ctx: Context, scope: Scope) {
        let model = ctx.model
        self.model = model
        content.margin = W.insets(16, 8, 16, 48)
        scroller = W.scroller(content)
        let title = W.label("Lyrics", .section)
        // Below the caption buttons, level with the page's title.
        title.margin = W.insets(24, Sidebar.stripHeight + 8, 24, 8)
        let panel = W.rows([(.auto, title), (.fill, scroller)])
        panel.width = 360
        panel.background = W.brush("LayerFillColorDefaultBrush")
        panel.borderBrush = W.brush("DividerStrokeColorDefaultBrush")
        panel.borderThickness = W.insets(1, 0, 0, 0)
        view = panel

        // Load when opened, and for each new song while open.
        bind(scope, read: { (model.showLyrics, model.nowPlaying?.videoId) }) { value, _ in
            if value.0 { Task { await model.loadLyrics() } }
        }
        bind(scope, read: { (model.lyrics, model.nowPlaying == nil) }) { [unowned self] value, _ in
            show(value.0, idle: value.1)
        }
        bind(scope, read: { () -> Int? in
            guard case .loaded(_, let lyrics) = model.lyrics else { return nil }
            // A touch early, so the line lights up as it's sung rather than after.
            return lyrics.lineIndex(at: model.position + 0.3)
        }) { [unowned self] index, _ in highlight(index) }
    }

    private func show(_ state: LyricsState, idle: Bool) {
        content.children.clear()
        lines = []
        current = nil
        switch state {
        case .none:
            content.children.append(W.status(idle ? "Nothing playing" : "Lyrics", icon: Glyph.lyrics))
        case .loading:
            content.children.append(W.spinner())
        case .unavailable:
            content.children.append(W.status("No lyrics", "YouTube Music has no lyrics for this song.",
                                             icon: Glyph.lyrics))
        case .failed(_, let message):
            content.children.append(W.status("Couldn't load lyrics", message, icon: Glyph.error))
        case .loaded(_, let lyrics):
            if lyrics.isTimed {
                for line in lyrics.lines {
                    let text = line.text.trimmingCharacters(in: .whitespaces)
                    let label = W.label(text.isEmpty ? "♪" : text, .section, lines: 0)
                    let start = line.start
                    let row = W.clickable(label, name: text) { [model] in model.seek(to: start) }
                    row.horizontalAlignment = .stretch
                    row.opacity = 0.5
                    content.children.append(row)
                    lines.append(row)
                }
            } else {
                let label = W.label(lyrics.text, lines: 0)
                label.isTextSelectionEnabled = true
                label.margin = W.insets(8, 0, 8, 0)
                content.children.append(label)
            }
            if let source = lyrics.source, !source.isEmpty {
                let credit = W.label(source, .caption, dim: true, lines: 2)
                credit.margin = W.insets(8, 12, 8, 0)
                content.children.append(credit)
            }
        }
    }

    private func highlight(_ index: Int?) {
        guard index != current else { return }
        if let current, lines.indices.contains(current) { lines[current].opacity = 0.5 }
        current = index
        guard let index, lines.indices.contains(index) else { return }
        let line = lines[index]
        line.opacity = 1
        // Bring it to about a third of the way down, smoothly.
        guard let top = try? line.transformToVisual(content)?.transformPoint(Point(x: 0, y: 0)).y else { return }
        _ = try? scroller.changeView(nil, max(Double(top) - scroller.viewportHeight * 0.35, 0), nil)
    }
}
