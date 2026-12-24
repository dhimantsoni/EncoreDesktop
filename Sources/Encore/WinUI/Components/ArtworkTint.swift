//
//  ArtworkTint.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import Foundation
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif
import UWP
import WinSDK
import WindowsFoundation
import WinUI
import YTMusicKit

/// The colour of a piece of artwork, for the soft wash behind a page's header.
@MainActor
enum ArtworkTint {
    private static var known: [URL: Color] = [:]

    /// Its average colour, made a little livelier; nil if the picture can't be read.
    static func color(of thumbnails: [Thumbnail]) async -> Color? {
        guard let url = thumbnails.best(atLeast: 32)?.sized(width: 32, height: 32) else { return nil }
        if let color = known[url] { return color }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let color = await Task.detached(operation: { average(data) }).value else { return nil }
        known[url] = color
        return color
    }

    /// Lays `color` over the top of a page, fading out below the header.
    static func wash(_ color: Color) -> LinearGradientBrush {
        let brush = LinearGradientBrush()
        brush.startPoint = Point(x: 0, y: 0)
        brush.endPoint = Point(x: 0, y: 1)
        for (alpha, offset) in [(120, 0.0), (60, 0.5), (0, 1)] as [(UInt8, Double)] {
            let stop = GradientStop()
            stop.color = Color(a: alpha, r: color.r, g: color.g, b: color.b)
            stop.offset = offset
            brush.gradientStops.append(stop)
        }
        return brush
    }

    // GDI+ reads the picture. Its C functions have no Swift import, so they're looked up by name.
    private typealias Startup = @convention(c) (UnsafeMutablePointer<UInt>, UnsafeRawPointer, UnsafeMutableRawPointer?) -> Int32
    private typealias Open = @convention(c) (UnsafePointer<WCHAR>, UnsafeMutablePointer<OpaquePointer?>) -> Int32
    private typealias Size = @convention(c) (OpaquePointer, UnsafeMutablePointer<UInt32>) -> Int32
    private typealias Pixel = @convention(c) (OpaquePointer, Int32, Int32, UnsafeMutablePointer<UInt32>) -> Int32
    private typealias Close = @convention(c) (OpaquePointer) -> Int32

    private struct StartupInput {
        var version: UInt32 = 1
        var debugCallback: UnsafeRawPointer?
        var noThread: Int32 = 0
        var noCodecs: Int32 = 0
    }

    private struct GDIPlus: @unchecked Sendable {
        let open: Open, width: Size, height: Size, pixel: Pixel, close: Close

        init?() {
            guard let library = "gdiplus.dll".withCString(encodedAs: UTF16.self, { LoadLibraryW($0) }) else { return nil }
            func find<F>(_ name: String, _: F.Type) -> F? {
                GetProcAddress(library, name).map { unsafeBitCast($0, to: F.self) }
            }
            guard let start = find("GdiplusStartup", Startup.self),
                  let open = find("GdipCreateBitmapFromFile", Open.self),
                  let width = find("GdipGetImageWidth", Size.self),
                  let height = find("GdipGetImageHeight", Size.self),
                  let pixel = find("GdipBitmapGetPixel", Pixel.self),
                  let close = find("GdipDisposeImage", Close.self) else { return nil }
            var token: UInt = 0
            var input = StartupInput()
            guard start(&token, &input, nil) == 0 else { return nil }
            (self.open, self.width, self.height, self.pixel, self.close) = (open, width, height, pixel, close)
        }
    }

    nonisolated private static let gdi = GDIPlus()

    nonisolated private static func average(_ picture: Data) -> Color? {
        guard let gdi else { return nil }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("encore-\(UUID().uuidString).img")
        defer { try? FileManager.default.removeItem(at: file) }
        guard (try? picture.write(to: file)) != nil else { return nil }
        var opened: OpaquePointer?
        let path = file.path.replacingOccurrences(of: "/", with: "\\")
        guard path.withCString(encodedAs: UTF16.self, { gdi.open($0, &opened) }) == 0, let image = opened else { return nil }
        defer { _ = gdi.close(image) }
        var width: UInt32 = 0, height: UInt32 = 0
        guard gdi.width(image, &width) == 0, gdi.height(image, &height) == 0, width > 0, height > 0 else { return nil }

        // Colourful pixels count for more, so a black border doesn't turn everything grey.
        var sum = (r: 0.0, g: 0.0, b: 0.0), weight = 0.0
        for y in stride(from: 0, to: Int32(height), by: 2) {
            for x in stride(from: 0, to: Int32(width), by: 2) {
                var argb: UInt32 = 0
                guard gdi.pixel(image, x, y, &argb) == 0 else { continue }
                let r = Double(argb >> 16 & 255), g = Double(argb >> 8 & 255), b = Double(argb & 255)
                let share = 8 + max(r, g, b) - min(r, g, b)
                sum = (sum.r + r * share, sum.g + g * share, sum.b + b * share)
                weight += share
            }
        }
        guard weight > 0 else { return nil }
        func byte(_ value: Double) -> UInt8 { UInt8(min(max(value / weight, 0), 255)) }
        return Color(a: 255, r: byte(sum.r), g: byte(sum.g), b: byte(sum.b))
    }
}
