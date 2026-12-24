//
//  Artwork.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import Foundation
import UWP
import WindowsFoundation
import WinUI
import YTMusicKit

/// Rounded artwork over a soft placeholder until it has loaded. WinUI downloads, decodes and
/// caches it off the main thread.
@MainActor
enum Artwork {
    static func view(_ thumbnails: [Thumbnail], size: Double, round: Bool = false) -> Border {
        let frame = Border()
        frame.width = size
        frame.height = size
        frame.horizontalAlignment = .left
        frame.verticalAlignment = .top
        frame.cornerRadius = W.corners(round ? size / 2 : size < 60 ? 4 : 8)
        frame.background = W.brush("ControlFillColorSecondaryBrush")
        // Twice the points, so it stays sharp on scaled displays.
        let pixels = Int(size * 2)
        guard let url = thumbnails.best(atLeast: pixels)?.sized(width: pixels, height: pixels) else { return frame }
        let bitmap = BitmapImage()
        bitmap.decodePixelType = .logical
        bitmap.decodePixelHeight = Int32(size)
        bitmap.uriSource = Uri(url.absoluteString)
        let image = Image()
        image.stretch = .uniformToFill
        image.horizontalAlignment = .center
        image.verticalAlignment = .center
        image.source = bitmap
        image.opacity = 0
        W.fades(image, seconds: 0.25)
        image.imageOpened.addHandler { sender, _ in (sender as? Image)?.opacity = 1 }
        frame.child = image
        return frame
    }

    /// Artwork under a dark veil, shown while pointed at, that holds `content`.
    static func veiled(_ artwork: Border, _ content: UIElement) -> (view: Grid, veil: Border) {
        let veil = Border()
        veil.width = artwork.width
        veil.height = artwork.height
        veil.horizontalAlignment = .left
        veil.verticalAlignment = .top
        veil.cornerRadius = artwork.cornerRadius
        veil.background = W.solid(Color(a: 110, r: 0, g: 0, b: 0))
        veil.child = content
        veil.opacity = 0
        W.fades(veil)
        let view = Grid()
        view.children.append(artwork)
        view.children.append(veil)
        return (view, veil)
    }

    /// An icon where artwork would be, such as Liked music's heart.
    static func tile(_ glyph: String, size: Double, round: Bool = false) -> Border {
        let frame = view([], size: size, round: round)
        frame.child = W.icon(glyph, size: size * 0.4)
        return frame
    }

    /// The account photo, round; a person until there is one.
    static func avatar(_ photo: [Thumbnail], size: Double) -> Border {
        photo.isEmpty ? tile(Glyph.person, size: size, round: true) : view(photo, size: size, round: true)
    }
}
