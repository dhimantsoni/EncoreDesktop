//
//  PlayerBar.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import YTMusicKit

/// Along the bottom: the song playing on the left, the transport and position in the middle,
/// the queue and volume on the right.
///
/// Each part binds to just what it shows, so the clock ticking only touches the slider and times.
@MainActor
enum PlayerBar {
    static func make(ctx: Context) -> Obj {
        let bar = obj(gtk_center_box_new())
        gtk_center_box_set_start_widget(c(bar), c(nowPlaying(ctx.model)))
        gtk_center_box_set_center_widget(c(bar), c(transport(ctx.model)))
        gtk_center_box_set_end_widget(c(bar), c(extras(ctx)))
        W.addClass(bar, "player-bar")

        // Errors from playback (a song that couldn't load…).
        let status = W.label("", "caption", "dim-label")
        W.align(status, h: GTK_ALIGN_CENTER)
        W.margins(status, top: 4)
        let model = ctx.model
        bind(status, read: { model.status ?? (model.isLoading ? "Loading…" : nil) }) { message in
            W.setText(status, message ?? "")
            W.setVisible(status, message != nil)
        }
        return W.vbox(spacing: 0, [status, bar])
    }

    /// Artwork, title and artists.
    private static func nowPlaying(_ model: AppModel) -> Obj {
        let artworkSlot = W.hbox()
        let title = W.label("Nothing playing", "now-title")
        let artists = W.label("Pick a song to start", "dim-label")
        let text = W.vbox(spacing: 1, [title, artists])
        W.align(text, v: GTK_ALIGN_CENTER)
        let view = W.hbox(spacing: 12, [artworkSlot, text])
        W.size(view, width: 320)
        bind(view, read: { model.nowPlaying }) { track in
            W.setText(title, track?.title ?? "Nothing playing")
            W.setText(artists, track?.artistNames ?? "Pick a song to start")
            gtk_widget_set_tooltip_text(c(view), track.map { "\($0.title) — \($0.artistNames)" } ?? "")
            W.removeAll(artworkSlot)
            W.append(artworkSlot, Artwork.view(track?.thumbnails ?? [], size: 44))
        }
        return view
    }

    /// Previous, play/pause, next, with the position underneath.
    private static func transport(_ model: AppModel) -> Obj {
        let previous = W.iconButton("media-skip-backward-symbolic", tooltip: "Previous", "flat", "circular",
                                    "transport-button") { model.previous() }
        let play = W.iconButton("media-playback-start-symbolic", tooltip: "Play", "circular", "play-button") {
            model.togglePause()
        }
        let next = W.iconButton("media-skip-forward-symbolic", tooltip: "Next", "flat", "circular",
                                "transport-button") { model.next() }
        bind(play, read: { model.isPaused || model.nowPlaying == nil }) { paused in
            gtk_button_set_icon_name(c(play), paused ? "media-playback-start-symbolic" : "media-playback-pause-symbolic")
            gtk_widget_set_tooltip_text(c(play), paused ? "Play" : "Pause")
        }
        bind(previous, read: { model.nowPlaying != nil }) { playing in
            gtk_widget_set_sensitive(c(previous), gbool(playing))
            gtk_widget_set_sensitive(c(next), gbool(playing))
        }
        let buttons = W.hbox(spacing: 10, [previous, play, next])
        W.align(buttons, h: GTK_ALIGN_CENTER)

        let elapsed = W.label("0:00", "caption", "numeric", "dim-label")
        let total = W.label("0:00", "caption", "numeric", "dim-label")
        gtk_label_set_xalign(c(elapsed), 1)
        W.size(elapsed, width: 40)
        W.size(total, width: 40)
        let slider = obj(gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, 0, 1, 1))
        gtk_scale_set_draw_value(c(slider), 0)
        W.size(slider, width: 460)
        onUserChange(slider) { model.seek(to: $0) }
        bind(slider, read: { (model.position, model.duration) }) { position, duration in
            gtk_range_set_range(c(slider), 0, max(duration, 1))
            gtk_range_set_value(c(slider), position)
            W.setText(elapsed, formatTime(position))
            W.setText(total, duration > 0 ? formatTime(duration) : "0:00")
        }
        let progress = W.hbox(spacing: 8, [elapsed, slider, total])
        for label in [elapsed, total] { W.align(label, v: GTK_ALIGN_CENTER) }
        W.addClass(progress, "progress")
        return W.vbox(spacing: 0, [buttons, progress])
    }

    /// The queue, and volume.
    private static func extras(_ ctx: Context) -> Obj {
        let model = ctx.model

        // Queue: what's playing and what's next, in a popover.
        let list = W.vbox(spacing: 2)
        W.margins(list, 6)
        let scroller = W.scroller(list)
        W.size(scroller, width: 380, height: 440)
        let popover = obj(gtk_popover_new())
        gtk_popover_set_child(c(popover), c(W.vbox(spacing: 0, [heading("Queue"), scroller])))
        bind(list, read: { (model.queue, model.current) }) { queue, current in
            W.removeAll(list)
            guard !queue.isEmpty else {
                W.append(list, W.status("Nothing queued", icon: "view-list-symbolic"))
                return
            }
            for (i, track) in queue.enumerated() {
                let row = TrackRow.view(track, ctx: ctx) { model.jump(to: i) }
                W.setVisible(row, i >= (current ?? 0))
                W.append(list, row)
            }
        }
        let queue = obj(gtk_menu_button_new())
        gtk_menu_button_set_icon_name(c(queue), "view-list-symbolic")
        gtk_menu_button_set_popover(c(queue), c(popover))
        gtk_widget_set_tooltip_text(c(queue), "Queue")
        W.addClass(queue, "flat")

        // Volume: click the speaker to mute, the slider to set it.
        var unmuted = 100.0
        let speaker = W.iconButton("audio-volume-high-symbolic", tooltip: "Mute", "flat") {
            if model.volume > 0 {
                unmuted = model.volume
                model.volume = 0
            } else {
                model.volume = unmuted
            }
        }
        let volume = obj(gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, 0, 100, 1))
        gtk_scale_set_draw_value(c(volume), 0)
        W.size(volume, width: 110)
        onUserChange(volume) { model.volume = min(max($0, 0), 100) }
        bind(volume, read: { model.volume }) { level in
            gtk_range_set_value(c(volume), level)
            let icon = level <= 0 ? "audio-volume-muted-symbolic"
                : level < 34 ? "audio-volume-low-symbolic"
                : level < 67 ? "audio-volume-medium-symbolic"
                : "audio-volume-high-symbolic"
            gtk_button_set_icon_name(c(speaker), icon)
            gtk_widget_set_tooltip_text(c(speaker), level <= 0 ? "Unmute" : "Mute")
        }
        let sound = W.hbox(spacing: 2, [speaker, volume])
        W.addClass(sound, "progress")

        // Lyrics: opens the panel beside the pages.
        let lyrics = obj(gtk_toggle_button_new())
        gtk_button_set_icon_name(c(lyrics), "media-view-subtitles-symbolic")
        gtk_widget_set_tooltip_text(c(lyrics), "Lyrics")
        W.addClass(lyrics, "flat")
        on(lyrics, "toggled") { model.showLyrics = gtk_toggle_button_get_active(c(lyrics)) != 0 }
        bind(lyrics, read: { model.showLyrics }) { show in
            if (gtk_toggle_button_get_active(c(lyrics)) != 0) != show {
                gtk_toggle_button_set_active(c(lyrics), gbool(show))
            }
        }

        let view = W.hbox(spacing: 6, [lyrics, queue, sound])
        W.align(view, h: GTK_ALIGN_END, v: GTK_ALIGN_CENTER)
        W.size(view, width: 320)
        return view
    }

    private static func heading(_ text: String) -> Obj {
        let l = W.label(text, "heading")
        W.margins(l, top: 10, bottom: 4, start: 14, end: 14)
        return l
    }
}
