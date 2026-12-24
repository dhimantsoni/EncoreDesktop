//
//  MPRIS.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import Foundation
import YTMusicKit

/// The desktop's media controls (GNOME's and KDE's, media keys, headset buttons, the lock
/// screen): Encore as an MPRIS player on the session bus.
@MainActor
final class MPRIS {
    private static var shared: MPRIS?
    private static let path = "/org/mpris/MediaPlayer2"
    private static let rootInterface = "org.mpris.MediaPlayer2"
    private static let playerInterface = "org.mpris.MediaPlayer2.Player"

    private let app: Obj
    private let window: Obj
    private let model: AppModel
    private var connection: OpaquePointer?
    /// Artwork files for the media controls, by song.
    private var artFiles: [String: URL] = [:]
    private var lastPosition = 0.0
    private var lastTick = Date()

    static func start(app: Obj, window: Obj, model: AppModel) {
        let mpris = MPRIS(app: app, window: window, model: model)
        shared = mpris
        g_bus_own_name(G_BUS_TYPE_SESSION, "org.mpris.MediaPlayer2.encore", GBusNameOwnerFlags(rawValue: 0),
                       { connection, _, _ in
                           guard let connection else { return }
                           MainActor.assumeIsolated { MPRIS.shared?.register(on: connection) }
                       }, nil, nil, nil, nil)
    }

    private init(app: Obj, window: Obj, model: AppModel) {
        self.app = app
        self.window = window
        self.model = model
    }

    // MARK: Registering

    private static var vtable: GDBusInterfaceVTable = {
        var table = GDBusInterfaceVTable()
        table.method_call = { _, _, _, interface, method, parameters, invocation, _ in
            let method = String(cString: method!)
            MainActor.assumeIsolated { MPRIS.shared?.call(method, parameters) }
            g_dbus_method_invocation_return_value(invocation, nil)
        }
        table.get_property = { _, _, _, interface, property, _, _ in
            let interface = String(cString: interface!)
            let property = String(cString: property!)
            // As an address: pointers can't cross into the main actor's closure.
            let address = MainActor.assumeIsolated {
                UInt(bitPattern: MPRIS.shared?.value(of: property, in: interface))
            }
            return OpaquePointer(bitPattern: address)
        }
        table.set_property = { _, _, _, _, property, value, _, _ in
            guard String(cString: property!) == "Volume", let value else { return 0 }
            let volume = g_variant_get_double(value)
            MainActor.assumeIsolated { MPRIS.shared?.model.volume = min(max(volume, 0), 1) * 100 }
            return 1
        }
        return table
    }()

    private func register(on connection: OpaquePointer) {
        guard let node = g_dbus_node_info_new_for_xml(Self.introspection, nil) else { return }
        for i in 0..<2 {
            guard let interface = node.pointee.interfaces[i] else { continue }
            g_dbus_connection_register_object(connection, Self.path, interface, &Self.vtable, nil, nil, nil)
        }
        self.connection = connection
        watch()
    }

    // MARK: Commands from the desktop

    private func call(_ method: String, _ parameters: OpaquePointer?) {
        let playing = model.nowPlaying != nil
        switch method {
        case "Raise": gtk_window_present(c(window))
        case "Quit": g_application_quit(c(app))
        case "Next": model.next()
        case "Previous": model.previous()
        case "PlayPause": if playing { model.togglePause() }
        case "Play": if playing && model.isPaused { model.togglePause() }
        case "Pause", "Stop": if playing && !model.isPaused { model.togglePause() }
        case "Seek":
            // Relative, in microseconds.
            model.seek(to: max(model.position + Double(int64(parameters, at: 0)) / 1_000_000, 0))
        case "SetPosition":
            model.seek(to: Double(int64(parameters, at: 1)) / 1_000_000)
        default:
            break
        }
    }

    private func int64(_ parameters: OpaquePointer?, at index: Int) -> gint64 {
        guard let parameters, let child = g_variant_get_child_value(parameters, gsize(index)) else { return 0 }
        defer { g_variant_unref(child) }
        return g_variant_get_int64(child)
    }

    // MARK: State for the desktop

    private func value(of property: String, in interface: String) -> OpaquePointer? {
        let track = model.nowPlaying
        switch property {
        case "CanQuit", "CanRaise", "CanControl": return g_variant_new_boolean(1)
        case "HasTrackList": return g_variant_new_boolean(0)
        case "Identity": return g_variant_new_string("Encore")
        case "DesktopEntry": return g_variant_new_string("io.github.dhimantsoni.Encore")
        case "SupportedUriSchemes", "SupportedMimeTypes": return strings([])
        case "PlaybackStatus":
            return g_variant_new_string(track == nil ? "Stopped" : model.isPaused ? "Paused" : "Playing")
        case "Rate", "MinimumRate", "MaximumRate": return g_variant_new_double(1)
        case "Volume": return g_variant_new_double(model.volume / 100)
        case "Position": return g_variant_new_int64(gint64(model.position * 1_000_000))
        case "Metadata": return metadata()
        case "CanGoNext": return g_variant_new_boolean(gbool((model.current ?? .max) < model.queue.count - 1))
        case "CanGoPrevious", "CanPlay", "CanPause": return g_variant_new_boolean(gbool(track != nil))
        case "CanSeek": return g_variant_new_boolean(gbool(track != nil && model.duration > 0))
        default: return nil
        }
    }

    private func metadata() -> OpaquePointer? {
        let dict = encore_dict_new()
        guard let track = model.nowPlaying else {
            encore_dict_add(dict, "mpris:trackid", g_variant_new_object_path("/org/mpris/MediaPlayer2/TrackList/NoTrack"))
            return encore_dict_end(dict)
        }
        let id = String(track.videoId.map { $0.isLetter || $0.isNumber ? $0 : "_" })
        encore_dict_add(dict, "mpris:trackid", g_variant_new_object_path("/io/github/dhimantsoni/Encore/track/\(id)"))
        encore_dict_add(dict, "xesam:title", g_variant_new_string(track.title))
        encore_dict_add(dict, "xesam:artist", strings(track.artists.map(\.name)))
        if let album = track.album?.name { encore_dict_add(dict, "xesam:album", g_variant_new_string(album)) }
        let length = model.duration > 0 ? model.duration : (track.duration ?? 0)
        if length > 0 { encore_dict_add(dict, "mpris:length", g_variant_new_int64(gint64(length * 1_000_000))) }
        if let art = artFiles[track.videoId] {
            encore_dict_add(dict, "mpris:artUrl", g_variant_new_string(art.absoluteString))
        }
        return encore_dict_end(dict)
    }

    private func strings(_ values: [String]) -> OpaquePointer? {
        let copies = values.map { strdup($0) }
        defer { copies.forEach { free($0) } }
        let pointers = copies.map { UnsafePointer($0) }
        return g_variant_new_strv(pointers, gssize(pointers.count))
    }

    // MARK: Telling the desktop what changed

    private func watch() {
        let model = model
        bind(window, read: {
            (model.nowPlaying, model.isPaused, model.volume, model.duration, model.queue.count, model.current)
        }) { [unowned self] track, _, _, _, _, _ in
            changed(["Metadata", "PlaybackStatus", "Volume", "CanGoNext", "CanGoPrevious", "CanPlay",
                     "CanPause", "CanSeek"])
            if let track { fetchArt(for: track) }
        }
        // Desktops interpolate the position themselves; they only hear about jumps.
        bind(window, read: { model.position }) { [unowned self] position in
            let expected = lastPosition + (model.isPaused ? 0 : Date().timeIntervalSince(lastTick))
            if abs(position - expected) > 1.5, let connection {
                encore_emit_int64(connection, Self.path, Self.playerInterface, "Seeked", gint64(position * 1_000_000))
            }
            lastPosition = position
            lastTick = Date()
        }
    }

    private func changed(_ properties: [String]) {
        guard let connection else { return }
        let dict = encore_dict_new()
        for property in properties {
            if let value = value(of: property, in: Self.playerInterface) { encore_dict_add(dict, property, value) }
        }
        encore_emit_properties_changed(connection, Self.path, Self.playerInterface, encore_dict_end(dict))
    }

    /// The artwork as a local file, which every desktop can show.
    private func fetchArt(for track: Track) {
        guard artFiles[track.videoId] == nil,
              let url = track.thumbnails.best(atLeast: 512)?.sized(width: 512, height: 512) else { return }
        Task { @MainActor in
            guard let file = await ArtworkCache.shared.file(for: url) else { return }
            artFiles[track.videoId] = file
            if model.nowPlaying?.videoId == track.videoId { changed(["Metadata"]) }
        }
    }

    private static let introspection = """
        <node>
          <interface name="org.mpris.MediaPlayer2">
            <method name="Raise"/>
            <method name="Quit"/>
            <property name="CanQuit" type="b" access="read"/>
            <property name="CanRaise" type="b" access="read"/>
            <property name="HasTrackList" type="b" access="read"/>
            <property name="Identity" type="s" access="read"/>
            <property name="DesktopEntry" type="s" access="read"/>
            <property name="SupportedUriSchemes" type="as" access="read"/>
            <property name="SupportedMimeTypes" type="as" access="read"/>
          </interface>
          <interface name="org.mpris.MediaPlayer2.Player">
            <method name="Next"/>
            <method name="Previous"/>
            <method name="Pause"/>
            <method name="PlayPause"/>
            <method name="Stop"/>
            <method name="Play"/>
            <method name="Seek"><arg name="Offset" type="x" direction="in"/></method>
            <method name="SetPosition">
              <arg name="TrackId" type="o" direction="in"/>
              <arg name="Position" type="x" direction="in"/>
            </method>
            <method name="OpenUri"><arg name="Uri" type="s" direction="in"/></method>
            <signal name="Seeked"><arg name="Position" type="x"/></signal>
            <property name="PlaybackStatus" type="s" access="read"/>
            <property name="Rate" type="d" access="readwrite"/>
            <property name="Metadata" type="a{sv}" access="read"/>
            <property name="Volume" type="d" access="readwrite"/>
            <property name="Position" type="x" access="read"/>
            <property name="MinimumRate" type="d" access="read"/>
            <property name="MaximumRate" type="d" access="read"/>
            <property name="CanGoNext" type="b" access="read"/>
            <property name="CanGoPrevious" type="b" access="read"/>
            <property name="CanPlay" type="b" access="read"/>
            <property name="CanPause" type="b" access="read"/>
            <property name="CanSeek" type="b" access="read"/>
            <property name="CanControl" type="b" access="read"/>
          </interface>
        </node>
        """
}
