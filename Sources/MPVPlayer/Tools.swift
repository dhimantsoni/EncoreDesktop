//
//  Tools.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import Foundation
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The yt-dlp and deno Encore runs, as the macOS app picks them. Packages carry both in
/// <prefix>/lib/encore beside <prefix>/bin/encore (scripts/fetch-tools.sh puts them there).
/// yt-dlp updates from Preferences go to ~/.local/share/encore/bin, since the package's copy
/// can't change; the newer of the two wins. Without either (`swift run`), Encore uses the ones
/// installed on the computer.
///
/// On Windows both ship in a "tools" folder beside Encore.exe, and updates go to
/// %LOCALAPPDATA%\Encore\bin. yt-dlp is its unpacked build there, a folder of its own: the
/// single yt-dlp.exe unpacks itself on every run, which takes longer than finding the song.
public enum Tools {
    public enum Source: Sendable, Equatable { case updated, bundled, installed }

    public struct Tool: Sendable, Equatable {
        public var path: String
        /// Its release, e.g. "2026.12.12"; nil for one installed on the computer.
        public var version: String?
        public var source: Source
    }

    /// Where a package puts the tools: lib/encore next to the app's bin folder, or on Windows
    /// the tools folder beside the app.
    public static var bundledFolder: URL? {
        guard let app = Bundle.main.executableURL?.resolvingSymlinksInPath() else { return nil }
        #if os(Windows)
            return app.deletingLastPathComponent().appendingPathComponent("tools")
        #else
            return app.deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("lib/encore")
        #endif
    }

    /// Where updates from Preferences go.
    public static var updatesFolder: URL {
        let env = ProcessInfo.processInfo.environment
        #if os(Windows)
            return URL(fileURLWithPath: env["LOCALAPPDATA"] ?? NSTemporaryDirectory())
                .appendingPathComponent("Encore").appendingPathComponent("bin")
        #else
            let data = env["XDG_DATA_HOME"]
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/share").path
            return URL(fileURLWithPath: data).appendingPathComponent("encore/bin")
        #endif
    }

    /// The yt-dlp to run: the newer of an update and the bundled copy, else an installed one.
    public static var ytdlp: Tool? {
        let updated = tool(in: updatesFolder, "yt-dlp", .updated)
        let bundled = bundledFolder.flatMap { tool(in: $0, "yt-dlp", .bundled) }
        if let updated, let bundled {
            // Versions are dates ("2026.12.12"), so they compare as text.
            return (updated.version ?? "") >= (bundled.version ?? "") ? updated : bundled
        }
        if let found = updated ?? bundled { return found }
        return findExecutable("yt-dlp").map { Tool(path: $0, version: nil, source: .installed) }
    }

    /// The JavaScript runtime for yt-dlp, as `name:path`: the bundled deno, else one installed.
    public static var jsRuntime: String? {
        if let deno = bundledFolder.flatMap({ tool(in: $0, "deno", .bundled) }) { return "deno:\(deno.path)" }
        return ["deno", "node", "bun"].lazy.compactMap { name in findExecutable(name).map { "\(name):\($0)" } }.first
    }

    /// A tool and its version, written beside it as "<name>.version".
    private static func tool(in folder: URL, _ name: String, _ source: Source) -> Tool? {
        #if os(Windows)
            let home = name == "yt-dlp" ? folder.appendingPathComponent(name) : folder
        #else
            let home = folder
        #endif
        let path = home.appendingPathComponent(executableName(name)).path
        guard FileManager.default.isExecutableFile(atPath: path) else { return nil }
        let version = try? String(contentsOf: folder.appendingPathComponent(name + ".version"), encoding: .utf8)
        return Tool(path: path, version: version?.trimmingCharacters(in: .whitespacesAndNewlines), source: source)
    }

    // MARK: Updating yt-dlp

    public enum UpdateError: Error, CustomStringConvertible {
        case download, checksum, unsupported, inUse

        public var description: String {
            switch self {
            case .download: "Couldn't download the update. Check your connection and try again."
            case .checksum: "The download didn't match yt-dlp's published checksum, so it wasn't installed."
            case .unsupported: "yt-dlp has no build for this computer's processor."
            case .inUse: "yt-dlp is busy loading a song. Try again in a moment."
            }
        }
    }

    /// yt-dlp's build for this processor, as its releases name it.
    private static var asset: String? {
        #if os(Windows)
            // x64; Windows on Arm runs it too.
            "yt-dlp_win.zip"
        #elseif arch(x86_64)
            "yt-dlp_linux"
        #elseif arch(arm64)
            "yt-dlp_linux_aarch64"
        #else
            nil
        #endif
    }

    /// The latest yt-dlp release's version (its tag), read from GitHub signed out.
    public static func latestYTDLP() async throws -> String {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/yt-dlp/yt-dlp/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else { throw UpdateError.download }
        return tag
    }

    /// Downloads yt-dlp's build for `version` from its official release, checks it against the
    /// release's SHA2-256SUMS, and installs it in `updatesFolder`.
    public static func installYTDLP(_ version: String) async throws {
        guard let asset else { throw UpdateError.unsupported }
        let base = URL(string: "https://github.com/yt-dlp/yt-dlp/releases/download/\(version)/")!
        guard let (sums, _) = try? await URLSession.shared.data(from: base.appendingPathComponent("SHA2-256SUMS")),
              let (binary, response) = try? await URLSession.shared.data(from: base.appendingPathComponent(asset)),
              (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.download }
        let expected = String(decoding: sums, as: UTF8.self).split(separator: "\n")
            .first { $0.hasSuffix(" \(asset)") }?.split(separator: " ").first.map { $0.lowercased() }

        let folder = updatesFolder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let download = folder.appendingPathComponent(".yt-dlp.download")
        try binary.write(to: download, options: .atomic)
        defer { try? FileManager.default.removeItem(at: download) }
        let actual = try await sha256(of: download)
        guard let expected, expected == actual else { throw UpdateError.checksum }

        #if os(Windows)
            try await unpack(download, to: folder.appendingPathComponent("yt-dlp"))
        #else
            let target = folder.appendingPathComponent(executableName("yt-dlp"))
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: download.path)
            // rename(2) swaps it in at once, over any earlier update.
            guard rename(download.path, target.path) == 0 else { throw UpdateError.download }
        #endif
        try version.write(to: folder.appendingPathComponent("yt-dlp.version"), atomically: true, encoding: .utf8)
    }

    #if os(Windows)
        /// Unpacks `archive` as the folder `target`, over any earlier one.
        private static func unpack(_ archive: URL, to target: URL) async throws {
            let files = FileManager.default
            let root = ProcessInfo.processInfo.environment["SystemRoot"] ?? "C:\\Windows"
            let new = target.appendingPathExtension("new"), old = target.appendingPathExtension("old")
            for leftover in [new, old] { try? files.removeItem(at: leftover) }
            try files.createDirectory(at: new, withIntermediateDirectories: true)
            defer { for leftover in [new, old] { try? files.removeItem(at: leftover) } }
            let (status, _, _) = try await runProcess("\(root)\\System32\\tar.exe", ["-xf", archive.path, "-C", new.path])
            guard status == 0,
                  files.fileExists(atPath: new.appendingPathComponent("yt-dlp.exe").path) else { throw UpdateError.download }
            // Windows won't rename a folder whose program is running, which leaves it as it was.
            if files.fileExists(atPath: target.path) {
                do { try files.moveItem(at: target, to: old) } catch { throw UpdateError.inUse }
            }
            try files.moveItem(at: new, to: target)
        }
    #endif

    /// The file's SHA-256 in lowercase hex, from the system's own tool.
    private static func sha256(of file: URL) async throws -> String? {
        #if os(Windows)
            // Prints a heading, the hash, then a status line.
            let root = ProcessInfo.processInfo.environment["SystemRoot"] ?? "C:\\Windows"
            let (_, out, _) = try await runProcess("\(root)\\System32\\certutil.exe", ["-hashfile", file.path, "SHA256"])
            return String(decoding: out, as: UTF8.self).split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                .first { $0.count == 64 && $0.allSatisfy(\.isHexDigit) }
        #else
            let (_, out, _) = try await runProcess("/usr/bin/sha256sum", [file.path])
            return String(decoding: out, as: UTF8.self).split(separator: " ").first.map(String.init)
        #endif
    }
}
