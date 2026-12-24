//
//  TrackRow.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import UWP
import WinUI
import YTMusicKit

/// A song as a row: artwork (or its number on an album), title, artists, length. Pointing at it
/// shows a play icon; the playing song shows a speaker, and its title in the accent colour.
@MainActor
enum TrackRow {
    static let padding = 6.0

    static func view(_ track: YTMusicKit.Track, ctx: Context, scope: Scope, number: Int? = nil,
                     action: @escaping @MainActor () -> Void) -> Button {
        let model = ctx.model
        let title = W.label(track.title)
        let playing = W.label(track.title, .strong)
        playing.foreground = W.brush("AccentTextFillColorPrimaryBrush") ?? title.foreground
        let text = W.vbox(spacing: 2, [title, playing, W.label(track.artistNames, .caption, dim: true)])
        text.verticalAlignment = .center
        let size = model.appearance.density.rowArtwork
        let play = W.icon(Glyph.play, size: 14), speaker = W.icon(Glyph.volume, size: 14)
        let marks = Grid()
        marks.children.append(play)
        marks.children.append(speaker)
        let leading: Grid, veil: UIElement
        var hidden: UIElement?
        if let number {
            let label = W.label("\(number)", dim: true)
            label.horizontalAlignment = .center
            label.verticalAlignment = .center
            speaker.foreground = playing.foreground
            leading = Grid()
            leading.width = size
            leading.height = size
            leading.children.append(label)
            leading.children.append(marks)
            marks.opacity = 0
            veil = marks
            hidden = label
        } else {
            for mark in [play, speaker] { mark.foreground = W.solid(W.white) }
            let art = Artwork.veiled(Artwork.view(track.thumbnails, size: size), marks)
            leading = art.view
            veil = art.veil
        }
        var cells: [(W.Track, FrameworkElement)] = [(.auto, leading), (.fill, text)]
        if let duration = track.duration, duration > 0 {
            let length = W.label(formatTime(duration), .caption, dim: true)
            length.verticalAlignment = .center
            cells.append((.auto, length))
        }
        let row = W.clickable(W.columns(spacing: 12, cells), padding: padding,
                              name: "\(track.title), \(track.artistNames)", action: action)
        row.horizontalAlignment = .stretch
        var isPlaying = false, isOver = false
        func update() {
            W.show(play, isOver || !isPlaying)
            W.show(speaker, isPlaying && !isOver)
            veil.opacity = isOver || isPlaying ? 1 : 0
            hidden?.opacity = isOver || isPlaying ? 0 : 0.65
        }
        W.onHover(row) { over in
            isOver = over
            update()
        }
        bind(scope, read: { model.nowPlaying?.videoId == track.videoId }) { nowPlaying, _ in
            isPlaying = nowPlaying
            W.show(title, !isPlaying)
            W.show(playing, isPlaying)
            update()
        }
        return row
    }

    /// Rows for `tracks`; clicking one plays it with the rest as the queue.
    static func list(_ tracks: [YTMusicKit.Track], ctx: Context, scope: Scope, numbered: Bool = false) -> StackPanel {
        let list = W.vbox(spacing: 2)
        list.margin = W.insets(-padding, 0, -padding, 0)
        for (i, track) in tracks.enumerated() {
            list.children.append(view(track, ctx: ctx, scope: scope, number: numbered ? i + 1 : nil) {
                ctx.model.play(tracks, from: i)
            })
        }
        return list
    }
}
