//
//  MediaControls.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import UWP
import WindowsFoundation
import YTMusicKit

/// Windows' media controls: the volume flyout and lock screen, media keys and headset buttons.
@MainActor
final class MediaControls {
    /// Never plays anything: Windows gives a desktop app its media controls through a player.
    private let host = MediaPlayer()

    init(model: AppModel, scope: Scope) {
        host.commandManager?.isEnabled = false
        guard let controls = host.systemMediaTransportControls else { return }
        controls.isPlayEnabled = true
        controls.isPauseEnabled = true
        controls.isNextEnabled = true
        controls.isPreviousEnabled = true
        controls.buttonPressed.addHandler { _, args in
            // Arrives on a thread of Windows' own.
            guard let button = args?.button else { return }
            Task { @MainActor in
                switch button {
                case .play: if model.isPaused { model.togglePause() }
                case .pause: if !model.isPaused { model.togglePause() }
                case .next: model.next()
                case .previous: model.previous()
                default: break
                }
            }
        }
        bind(scope, read: { model.nowPlaying }) { track, _ in
            controls.isEnabled = track != nil
            guard let track, let display = controls.displayUpdater else { return }
            display.type = .music
            display.musicProperties?.title = track.title
            display.musicProperties?.artist = track.artistNames
            display.musicProperties?.albumTitle = track.album?.name ?? ""
            if let artwork = track.thumbnails.best(atLeast: 300)?.sized(width: 300, height: 300) {
                display.thumbnail = RandomAccessStreamReference.createFromUri(Uri(artwork.absoluteString))
            }
            try? display.update()
        }
        bind(scope, read: { (model.nowPlaying != nil, model.isPaused) }) { value, _ in
            controls.playbackStatus = !value.0 ? .stopped : value.1 ? .paused : .playing
        }
    }
}
