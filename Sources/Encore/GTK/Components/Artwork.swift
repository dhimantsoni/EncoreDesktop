//
//  Artwork.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import Foundation
import YTMusicKit

/// A decoded image. GdkTextures are immutable, so safe to hand between threads.
private struct Texture: @unchecked Sendable { let pointer: Obj }

/// Rounded artwork with a soft placeholder until it has loaded.
///
/// Fetched at the size it's shown (times the display's scale) and decoded off the main thread;
/// recently shown artwork stays decoded, so pages you come back to show it at once.
@MainActor
enum Artwork {
    /// The display's scale (2 on HiDPI), set once the window is on screen.
    static var scale: Int32 = 1

    private static var textures: [URL: Texture] = [:]
    private static var order: [URL] = []
    private static let limit = 600

    /// `width` x `height` points of artwork; square unless `height` is given.
    static func view(_ thumbnails: [Thumbnail], size: Int32, height: Int32? = nil, round: Bool = false) -> Obj {
        let height = height ?? size
        // The overlay sizes to the placeholder; the picture covers it, cropped to fit.
        let placeholder = obj(gtk_box_new(GTK_ORIENTATION_VERTICAL, 0))
        W.size(placeholder, width: size, height: height)
        let picture = obj(gtk_picture_new())
        gtk_picture_set_content_fit(c(picture), GTK_CONTENT_FIT_COVER)
        let overlay = obj(gtk_overlay_new())
        gtk_overlay_set_child(c(overlay), c(placeholder))
        gtk_overlay_add_overlay(c(overlay), c(picture))
        gtk_widget_set_overflow(c(overlay), GTK_OVERFLOW_HIDDEN)
        W.align(overlay, h: GTK_ALIGN_START, v: GTK_ALIGN_START)
        W.addClass(overlay, "artwork")
        if round { W.addClass(overlay, "round") }
        load(thumbnails, width: size, height: height, into: picture)
        return overlay
    }

    private static func load(_ thumbnails: [Thumbnail], width: Int32, height: Int32, into picture: Obj) {
        let pixels = Int(max(width, height) * scale)
        guard let url = thumbnails.best(atLeast: pixels)?
            .sized(width: Int(width * scale), height: Int(height * scale))
        else { return }
        if let texture = textures[url] {
            gtk_picture_set_paintable(c(picture), c(texture.pointer))
            return
        }
        g_object_ref(picture)
        Task { @MainActor in
            defer { g_object_unref(picture) }
            guard let texture = await texture(for: url) else { return }
            gtk_picture_set_paintable(c(picture), c(texture))
        }
    }

    /// The artwork at `url`, decoded (a GdkTexture this cache keeps a reference to).
    static func texture(for url: URL) async -> Obj? {
        if let texture = textures[url] { return texture.pointer }
        guard let file = await ArtworkCache.shared.file(for: url) else { return nil }
        let decoded = await Task.detached(priority: .userInitiated) { () -> Texture? in
            gdk_texture_new_from_filename(file.path, nil).map { Texture(pointer: obj($0)) }
        }.value
        guard let decoded else { return nil }
        remember(decoded, for: url)
        return decoded.pointer
    }

    /// The account photo (or initials until it loads), round, as GNOME shows people.
    static func avatar(name: String?, photo: [Thumbnail], size: Int32) -> Obj {
        let avatar = obj(adw_avatar_new(size, name, gbool(name != nil)))
        let pixels = Int(size * scale)
        guard let url = photo.best(atLeast: pixels)?.sized(width: pixels, height: pixels) else { return avatar }
        g_object_ref(avatar)
        Task { @MainActor in
            defer { g_object_unref(avatar) }
            guard let texture = await texture(for: url) else { return }
            adw_avatar_set_custom_image(c(avatar), c(texture))
        }
        return avatar
    }

    private static func remember(_ texture: Texture, for url: URL) {
        if let old = textures[url] {
            g_object_unref(old.pointer)
        } else {
            order.append(url)
        }
        textures[url] = texture
        if order.count > limit, let oldest = textures.removeValue(forKey: order.removeFirst()) {
            g_object_unref(oldest.pointer)
        }
    }
}
