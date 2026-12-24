//
//  MPV.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CMPV
import Foundation

/// A thin wrapper over libmpv for audio playback.
///
/// mpv plays its playlist gaplessly; entries are direct stream URLs from `YTDLP`.
/// Events arrive on mpv's own thread through `onEvent`.
public final class MPV: @unchecked Sendable {
    public enum Event: Sendable {
        case position(Double)
        case duration(Double)
        case paused(Bool)
        /// Index into the playlist of the entry now playing, or nil when idle.
        case playlistIndex(Int?)
        /// A file stopped because of an error (e.g. yt-dlp failed to resolve it).
        case failed(String)
        /// A warning or error from mpv.
        case log(String)
    }

    public struct Failure: Error, CustomStringConvertible {
        public let description: String
    }

    // shortcut: never destroyed; the player lives as long as the app.
    private let handle: OpaquePointer
    public var onEvent: (@Sendable (Event) -> Void)?

    /// Stream URLs come from `YTDLP`; mpv's own ytdl hook is off (see `YTDLP` for why).
    public init() throws {
        // libmpv refuses to start unless numbers use the C locale; GTK sets the user's.
        setlocale(LC_NUMERIC, "C")
        guard let handle = mpv_create() else { throw Failure(description: "mpv_create failed") }
        self.handle = handle

        let options: [(String, String)] = [
            ("vid", "no"),
            ("idle", "yes"),
            ("terminal", "no"),
            ("ytdl", "no"),
            ("gapless-audio", "weak"),
            ("prefetch-playlist", "yes"),
        ]
        for (name, value) in options {
            try check(mpv_set_option_string(handle, name, value), "set \(name)")
        }
        try check(mpv_initialize(handle), "initialize")
        mpv_request_log_messages(handle, "warn")

        mpv_observe_property(handle, 0, "time-pos", MPV_FORMAT_DOUBLE)
        mpv_observe_property(handle, 0, "duration", MPV_FORMAT_DOUBLE)
        mpv_observe_property(handle, 0, "pause", MPV_FORMAT_FLAG)
        mpv_observe_property(handle, 0, "playlist-pos", MPV_FORMAT_INT64)

        let thread = Thread { [unowned self] in self.eventLoop() }
        thread.name = "mpv events"
        thread.start()
    }

    // MARK: Commands

    /// Replace the playlist with `url` and play it.
    public func play(_ url: String) throws {
        try command("loadfile", url, "replace")
        try setPaused(false)
    }

    /// Add `url` to the end of the playlist.
    public func append(_ url: String) throws {
        try command("loadfile", url, "append")
    }

    public func setPaused(_ paused: Bool) throws {
        try check(mpv_set_property_string(handle, "pause", paused ? "yes" : "no"), "pause")
    }

    public func seek(to seconds: Double) throws {
        try command("seek", String(seconds), "absolute")
    }

    public func jump(to index: Int) throws {
        try check(mpv_set_property_string(handle, "playlist-pos", String(index)), "playlist-pos")
    }

    /// Play the song over and over, or the whole playlist.
    public func setLoop(song: Bool, playlist: Bool) throws {
        try check(mpv_set_property_string(handle, "loop-file", song ? "inf" : "no"), "loop-file")
        try check(mpv_set_property_string(handle, "loop-playlist", playlist ? "inf" : "no"), "loop-playlist")
    }

    /// Take the playlist's entries from `index` on out again.
    public func removeEntries(from index: Int, count: Int) throws {
        for _ in 0..<max(count - index, 0) { try command("playlist-remove", String(index)) }
    }

    public func next() throws { try command("playlist-next") }
    public func previous() throws { try command("playlist-prev") }

    public func setVolume(_ percent: Double) throws {
        try check(mpv_set_property_string(handle, "volume", String(percent)), "volume")
    }

    public func command(_ args: String...) throws {
        let cArgs = args.map { strdup($0) } + [nil]
        defer { cArgs.forEach { free($0) } }
        var pointers = cArgs.map { UnsafePointer($0) }
        try check(mpv_command(handle, &pointers), args.joined(separator: " "))
    }

    // MARK: Events

    private func eventLoop() {
        while true {
            guard let event = mpv_wait_event(handle, -1)?.pointee else { continue }
            switch event.event_id {
            case MPV_EVENT_SHUTDOWN:
                return
            case MPV_EVENT_PROPERTY_CHANGE:
                guard let prop = event.data?.assumingMemoryBound(to: mpv_event_property.self).pointee
                else { continue }
                handle(property: prop)
            case MPV_EVENT_LOG_MESSAGE:
                guard let msg = event.data?.assumingMemoryBound(to: mpv_event_log_message.self).pointee
                else { continue }
                let text = "[\(String(cString: msg.prefix))] \(String(cString: msg.text))"
                onEvent?(.log(text.trimmingCharacters(in: .newlines)))
            case MPV_EVENT_END_FILE:
                guard let end = event.data?.assumingMemoryBound(to: mpv_event_end_file.self).pointee,
                      end.reason == MPV_END_FILE_REASON_ERROR
                else { continue }
                onEvent?(.failed(String(cString: mpv_error_string(end.error))))
            default:
                continue
            }
        }
    }

    private func handle(property prop: mpv_event_property) {
        let name = String(cString: prop.name)
        let data = prop.format == MPV_FORMAT_NONE ? nil : prop.data
        switch name {
        case "time-pos":
            onEvent?(.position(data?.load(as: Double.self) ?? 0))
        case "duration":
            onEvent?(.duration(data?.load(as: Double.self) ?? 0))
        case "pause":
            onEvent?(.paused((data?.load(as: Int32.self) ?? 0) != 0))
        case "playlist-pos":
            let index = data?.load(as: Int64.self) ?? -1
            onEvent?(.playlistIndex(index >= 0 ? Int(index) : nil))
        default:
            break
        }
    }

    private func check(_ status: Int32, _ what: String) throws {
        guard status >= 0 else {
            throw Failure(description: "mpv \(what): \(String(cString: mpv_error_string(status)))")
        }
    }
}
