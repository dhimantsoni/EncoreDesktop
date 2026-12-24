//
//  LyricsPanel.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import YTMusicKit

/// The playing song's lyrics beside the pages. Timed lyrics follow the song: the line being
/// sung lights up and scrolls into view, and clicking a line jumps there.
@MainActor
final class LyricsPanel {
    let view: Obj
    private let model: AppModel
    private let content = W.vbox(spacing: 14)
    private let scroller: Obj
    private var lines: [Obj] = []
    private var current: Int?
    private var animation: Obj?

    init(ctx: Context) {
        model = ctx.model
        W.margins(content, top: 18, bottom: 48, start: 24, end: 24)
        scroller = W.scroller(content)
        let title = W.label("Lyrics", "title-4")
        W.margins(title, top: 16, bottom: 4, start: 24, end: 24)
        view = W.vbox(spacing: 0, [title, scroller])
        W.size(view, width: 380)
        W.addClass(view, "lyrics-panel")

        let model = model
        // Load when opened, and for each new song while open.
        bind(view, read: { (model.showLyrics, model.nowPlaying?.videoId) }) { show, _ in
            if show { Task { await model.loadLyrics() } }
        }
        bind(content, read: { (model.lyrics, model.nowPlaying == nil) }) { [unowned self] state, idle in
            show(state, idle: idle)
        }
        bind(scroller, read: { () -> Int? in
            guard case .loaded(_, let lyrics) = model.lyrics else { return nil }
            // A touch early, so the line lights up as it's sung rather than after.
            return lyrics.lineIndex(at: model.position + 0.3)
        }) { [unowned self] index in highlight(index) }
    }

    private func show(_ state: LyricsState, idle: Bool) {
        W.removeAll(content)
        lines = []
        current = nil
        switch state {
        case .none:
            W.append(content, W.status(idle ? "Nothing playing" : "Lyrics", icon: "media-view-subtitles-symbolic"))
        case .loading:
            let spinner = W.spinner()
            W.margins(spinner, top: 48)
            W.append(content, spinner)
        case .unavailable:
            W.append(content, W.status("No lyrics", "YouTube Music has no lyrics for this song.",
                                       icon: "media-view-subtitles-symbolic"))
        case .failed(_, let message):
            W.append(content, W.status("Couldn't load lyrics", message, icon: "network-error-symbolic"))
        case .loaded(_, let lyrics):
            if lyrics.isTimed {
                for line in lyrics.lines {
                    let text = line.text.trimmingCharacters(in: .whitespaces)
                    let label = W.label(text.isEmpty ? "♪" : text, lines: 6)
                    gtk_label_set_ellipsize(c(label), PANGO_ELLIPSIZE_NONE)
                    let start = line.start
                    let row = W.clickable(label, "lyric-line") { [model] in model.seek(to: start) }
                    W.append(content, row)
                    lines.append(row)
                }
            } else {
                let label = W.label(lyrics.text, "lyrics-text", lines: 10_000)
                gtk_label_set_ellipsize(c(label), PANGO_ELLIPSIZE_NONE)
                gtk_label_set_selectable(c(label), 1)
                W.append(content, label)
            }
            if let source = lyrics.source, !source.isEmpty {
                let credit = W.label(source, "caption", "dim-label", lines: 2)
                W.margins(credit, top: 12)
                W.append(content, credit)
            }
        }
    }

    private func highlight(_ index: Int?) {
        guard index != current else { return }
        if let current, lines.indices.contains(current) { W.setClass(lines[current], "current", false) }
        current = index
        guard let index, lines.indices.contains(index) else { return }
        W.setClass(lines[index], "current", true)
        scroll(to: lines[index])
    }

    /// Bring the sung line to about a third of the way down, smoothly.
    private func scroll(to line: Obj) {
        var origin = graphene_point_t(x: 0, y: 0)
        var point = graphene_point_t(x: 0, y: 0)
        guard gtk_widget_compute_point(c(line), c(content), &origin, &point) != 0 else { return }
        let adjustment = obj(gtk_scrolled_window_get_vadjustment(c(scroller)))
        let page = gtk_adjustment_get_page_size(c(adjustment))
        let upper = gtk_adjustment_get_upper(c(adjustment))
        let target = min(max(Double(point.y) - page * 0.35, 0), max(upper - page, 0))
        if let animation { adw_animation_skip(c(animation)); g_object_unref(animation) }
        let move = obj(adw_timed_animation_new(
            c(scroller), gtk_adjustment_get_value(c(adjustment)), target, 450,
            adw_property_animation_target_new(c(adjustment), "value")))
        animation = move
        adw_animation_play(c(move))
    }
}
