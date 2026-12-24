//
//  ArtworkCache.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import Foundation
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif
import YTMusicKit

/// Downloads artwork once into the cache folder; the UI decodes it from there.
actor ArtworkCache {
    static let shared = ArtworkCache()

    private let folder: URL
    private var downloads: [URL: Task<URL?, Never>] = [:]

    init() {
        let env = ProcessInfo.processInfo.environment
        #if os(Windows)
            let base = URL(fileURLWithPath: env["LOCALAPPDATA"] ?? NSTemporaryDirectory())
                .appendingPathComponent("Encore").appendingPathComponent("Cache")
        #else
            let base = URL(fileURLWithPath: env["XDG_CACHE_HOME"]
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".cache").path)
                .appendingPathComponent("encore")
        #endif
        folder = base.appendingPathComponent("artwork")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// The artwork at `url` as a local file, downloading it the first time.
    func file(for url: URL) async -> URL? {
        let file = folder.appendingPathComponent(Self.name(for: url))
        if FileManager.default.fileExists(atPath: file.path) { return file }
        if let download = downloads[url] { return await download.value }
        let download = Task<URL?, Never> {
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty,
                  (try? data.write(to: file, options: .atomic)) != nil
            else { return nil }
            return file
        }
        downloads[url] = download
        let result = await download.value
        downloads[url] = nil
        return result
    }

    /// A stable file name for a URL (FNV-1a, 64-bit).
    static func name(for url: URL) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in url.absoluteString.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100_0000_01b3
        }
        return String(hash, radix: 16)
    }
}

extension Thumbnail {
    /// Google's image servers resize on request (`=w120-h120-…` in the URL); others
    /// (video stills) come as they are.
    func sized(width: Int, height: Int) -> URL {
        let s = url.absoluteString
        guard s.contains("googleusercontent.com") || s.contains("ggpht.com"),
              let r = s.range(of: #"=w\d+-h\d+"#, options: .regularExpression)
        else { return url }
        return URL(string: s.replacingCharacters(in: r, with: "=w\(width)-h\(height)")) ?? url
    }
}
