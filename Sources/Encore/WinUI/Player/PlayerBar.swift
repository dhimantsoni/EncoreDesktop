//
//  PlayerBar.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import UWP
import WindowsFoundation
import WinUI
import YTMusicKit

/// Along the bottom: the song playing on the left, the transport and position in the middle,
/// lyrics, the queue and volume on the right.
///
/// Each part binds to just what it shows, so the clock ticking only touches the slider and times.
/// While a song is on its way, a ring turns where the play button's icon is.
@MainActor
enum PlayerBar {
    static func make(ctx: Context, scope: Scope) -> FrameworkElement {
        let model = ctx.model
        let bar = W.columns(spacing: 16, [
            (.fill, nowPlaying(model, scope)), (.fixed(440), transport(model, scope)), (.fill, extras(ctx, scope)),
        ])
        bar.padding = W.insets(16, 0, 16, 0)
        bar.height = 88
        // A light wash of the song's artwork, turning into the next song's as it changes.
        let tint = Border()
        tint.child = bar
        let clear = Color(a: 0, r: 0, g: 0, b: 0)
        tint.background = W.solid(clear)
        let transition = BrushTransition()
        transition.duration = TimeSpan(duration: 4_000_000)
        tint.backgroundTransition = transition
        bind(scope, read: { model.nowPlaying }) { track, shown in
            Task {
                var color = clear
                if let track, let found = await ArtworkTint.color(of: track.thumbnails) {
                    color = Color(a: 56, r: found.r, g: found.g, b: found.b)
                }
                // Unless another song has started meanwhile.
                if shown.isAlive { tint.background = W.solid(color) }
            }
        }
        let view = Border()
        view.child = tint
        view.background = W.brush("LayerFillColorDefaultBrush")
        view.borderBrush = W.brush("DividerStrokeColorDefaultBrush")
        view.borderThickness = W.insets(0, 1, 0, 0)
        return view
    }

    /// Problems with playback (a song that couldn't load…), over the end of the page for a few
    /// seconds.
    static func notice(_ model: AppModel, _ scope: Scope) -> FrameworkElement {
        let text = W.label("", lines: 3)
        let view = Border()
        view.child = text
        view.padding = W.insets(16, 10, 16, 12)
        view.margin = W.insets(24, 0, 24, 16)
        view.maxWidth = 560
        view.horizontalAlignment = .center
        view.verticalAlignment = .bottom
        view.cornerRadius = W.corners(8)
        view.background = W.brush("SolidBackgroundFillColorTertiaryBrush")
        view.borderBrush = W.brush("SurfaceStrokeColorDefaultBrush")
        view.borderThickness = W.insets(1, 1, 1, 1)
        view.isHitTestVisible = false
        W.fades(view, seconds: 0.2)
        bind(scope, read: { model.status }) { message, _ in
            view.opacity = message == nil ? 0 : 1
            guard let message else { return }
            text.text = message
            Task {
                try? await Task.sleep(for: .seconds(6))
                if model.status == message { model.status = nil }
            }
        }
        return view
    }

    private static func nowPlaying(_ model: AppModel, _ scope: Scope) -> FrameworkElement {
        let holder = Border()
        holder.verticalAlignment = .center
        bind(scope, read: { model.nowPlaying }) { track, _ in
            let text = W.vbox(spacing: 1, [
                W.label(track?.title ?? "Nothing playing", .strong),
                W.label(track?.artistNames ?? "Pick a song to start", .caption, dim: true),
            ])
            text.verticalAlignment = .center
            let artwork = track.map { Artwork.view($0.thumbnails, size: 56) } ?? Artwork.tile(Glyph.music, size: 56)
            holder.child = W.columns(spacing: 12, [(.auto, artwork), (.fill, text)])
        }
        return holder
    }

    /// Shuffle, previous, play/pause, next and repeat, with the position underneath.
    private static func transport(_ model: AppModel, _ scope: Scope) -> FrameworkElement {
        let previous = W.iconButton(Glyph.previous, tooltip: "Previous") { model.previous() }

        let next = W.iconButton(Glyph.next, tooltip: "Next") { model.next() }
        let play = Button()
        W.onClick(play) { if !model.isLoading { model.togglePause() } }
        if let style = W.resource("AccentButtonStyle") as? Style { play.style = style }
        play.width = 36
        play.height = 36
        play.padding = W.insets(0, 0, 0, 0)
        play.cornerRadius = W.corners(18)
        let icon = W.icon(Glyph.play, size: 15)
        let ring = ProgressRing()
        ring.width = 18
        ring.height = 18
        ring.minWidth = 0
        ring.minHeight = 0
        ring.foreground = W.brush("TextOnAccentFillColorPrimaryBrush")
        let face = Grid()
        face.children.append(icon)
        face.children.append(ring)
        play.content = face
        bind(scope, read: { (model.nowPlaying != nil, model.isPaused, model.isLoading) }) { value, _ in
            let (hasTrack, isPaused, isLoading) = value
            let paused = isPaused || !hasTrack
            icon.text = paused ? Glyph.play : Glyph.pause
            W.show(icon, !isLoading)
            W.show(ring, isLoading)
            ring.isActive = isLoading
            W.describe(play, isLoading ? "Loading" : paused ? "Play" : "Pause")
            previous.isEnabled = hasTrack
            next.isEnabled = hasTrack
            play.isEnabled = hasTrack || isLoading
        }
        let shuffle = toggle(scope, read: { model.isShuffled ? (Glyph.shuffle, "Shuffle is on", true)
            : (Glyph.shuffle, "Shuffle", false) }) { model.toggleShuffle() }
        let again = toggle(scope, read: {
            switch model.repeatMode {
            case .off: (Glyph.repeatAll, "Repeat", false)
            case .all: (Glyph.repeatAll, "Repeating the queue", true)
            case .one: (Glyph.repeatOne, "Repeating this song", true)
            }
        }) {
            model.repeatMode = switch model.repeatMode {
            case .off: .all
            case .all: .one
            case .one: .off
            }
        }
        let buttons = W.hbox(spacing: 8, [shuffle, previous, play, next, again])
        for button in [shuffle, previous, next, again] { button.verticalAlignment = .center }
        buttons.horizontalAlignment = .center

        let elapsed = W.label("0:00", .caption, dim: true)
        let total = W.label("0:00", .caption, dim: true)
        for time in [elapsed, total] {
            time.verticalAlignment = .center
            time.textAlignment = .center
        }
        let slider = UserSlider(name: "Position") { model.seek(to: $0) }
        bind(scope, read: { (model.position, model.duration) }) { value, _ in
            let (position, duration) = value
            slider.show(position, of: max(duration, 1))
            elapsed.text = formatTime(position)
            total.text = formatTime(duration)
        }
        let timeline = W.columns(spacing: 8, [(.fixed(44), elapsed), (.fill, slider.view), (.fixed(44), total)])
        // A slider keeps room around its track that the buttons can use.
        timeline.margin = W.insets(0, -3, 0, -6)
        let view = W.vbox([buttons, timeline])
        view.verticalAlignment = .center
        return view
    }

    /// An icon that's quiet while off, and in the accent colour while on.
    private static func toggle(_ scope: Scope, read: @escaping @MainActor () -> (glyph: String, name: String, isOn: Bool),
                               action: @escaping @MainActor () -> Void) -> Button {
        let icon = W.icon("", size: 14)
        let button = W.iconButton("", tooltip: read().name, action: action)
        button.content = icon
        bind(scope, read: read) { state, _ in
            icon.text = state.glyph
            icon.foreground = W.brush(state.isOn ? "AccentTextFillColorPrimaryBrush" : "TextFillColorSecondaryBrush")
            W.describe(button, state.name)
        }
        return button
    }

    /// Lyrics, the queue, and volume.
    private static func extras(_ ctx: Context, _ scope: Scope) -> FrameworkElement {
        let model = ctx.model
        let lyrics = W.iconButton(Glyph.lyrics, tooltip: "Lyrics") { model.showLyrics.toggle() }
        let lyricsIcon = W.icon(Glyph.lyrics)
        lyrics.content = lyricsIcon
        bind(scope, read: { model.showLyrics }) { showing, _ in
            // In the accent colour while the panel is open.
            if showing { lyricsIcon.foreground = W.brush("AccentTextFillColorPrimaryBrush") }
            else { try? lyricsIcon.clearValue(TextBlock.foregroundProperty) }
        }

        // Queue: what's playing and what's next, built when opened.
        let holder = Border()
        holder.width = 380
        holder.maxHeight = 460
        let flyout = Flyout()
        flyout.content = holder
        var open: Scope?
        flyout.opening.addHandler { _, _ in
            MainActor.assumeIsolated {
                let shown = scope.child()
                open = shown
                bind(shown, read: { (model.queue, model.current) }) { value, inner in
                    let (queue, current) = value
                    let list = W.vbox(spacing: 2, [W.label("Queue", .section)])
                    for (i, track) in queue.enumerated() where i >= (current ?? 0) {
                        list.children.append(TrackRow.view(track, ctx: ctx, scope: inner) { model.jump(to: i) })
                    }
                    if queue.isEmpty { list.children.append(W.label("Nothing queued", dim: true)) }
                    holder.child = W.scroller(list)
                }
            }
        }
        flyout.closed.addHandler { _, _ in
            MainActor.assumeIsolated {
                open?.end()
                holder.child = nil
            }
        }
        let queue = W.iconButton(Glyph.queue, tooltip: "Queue") {}
        queue.flyout = flyout

        // Volume opens over the speaker, as in the taskbar: mute, the slider, the level.
        var unmuted = 100.0
        let mute = W.iconButton(Glyph.volume, tooltip: "Mute") {
            if model.volume > 0 {
                unmuted = model.volume
                model.volume = 0
            } else {
                model.volume = unmuted
            }
        }
        let volume = UserSlider(name: "Volume") { model.volume = $0 }
        volume.view.width = 180
        let percent = W.label("100", dim: true)
        percent.width = 28
        percent.textAlignment = .right
        percent.verticalAlignment = .center
        let volumeFlyout = Flyout()
        volumeFlyout.content = W.hbox(spacing: 8, [mute, volume.view, percent])
        let speakerIcon = W.icon(Glyph.volume), muteIcon = W.icon(Glyph.volume)
        let speaker = W.iconButton(Glyph.volume, tooltip: "Volume") {}
        speaker.content = speakerIcon
        speaker.flyout = volumeFlyout
        mute.content = muteIcon
        bind(scope, read: { model.volume }) { level, _ in
            volume.show(level, of: 100)
            percent.text = "\(Int(level.rounded()))"
            for icon in [speakerIcon, muteIcon] { icon.text = level > 0 ? Glyph.volume : Glyph.mute }
            W.describe(mute, level > 0 ? "Mute" : "Unmute")
        }
        let view = W.hbox(spacing: 4, [lyrics, queue, speaker])
        view.horizontalAlignment = .right
        view.verticalAlignment = .center
        return view
    }
}

/// A slider that reports only what the user does to it, not the values it's given to show. A slim
/// line until it's pointed at; then its thumb appears.
@MainActor
final class UserSlider {
    let view = Slider()
    private var showing = false

    init(name: String, onChange: @escaping @MainActor (Double) -> Void) {
        view.isThumbToolTipEnabled = false
        view.verticalAlignment = .center
        AutomationProperties.setName(view, name)
        if let resources = view.resources {
            let clear = W.solid(Color(a: 0, r: 0, g: 0, b: 0))
            for key in ["SliderOuterThumbBackground", "SliderThumbBorderBrush", "SliderThumbBackground",
                        "SliderThumbBackgroundDisabled"] { _ = resources.insert(key, clear) }
            if let track = W.brush("ControlStrongFillColorDisabledBrush") {
                for state in ["", "PointerOver", "Pressed"] { _ = resources.insert("SliderTrackFill\(state)", track) }
            }
        }
        view.valueChanged.addHandler { [weak self] _, args in
            guard let value = args?.newValue else { return }
            MainActor.assumeIsolated {
                guard let self, !self.showing else { return }
                onChange(value)
            }
        }
    }

    func show(_ value: Double, of maximum: Double) {
        showing = true
        defer { showing = false }
        view.maximum = maximum
        view.value = value
    }
}
