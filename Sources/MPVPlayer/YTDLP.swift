//
//  YTDLP.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import Foundation

/// Resolves YouTube Music videos to direct audio stream URLs with yt-dlp.
///
/// mpv's built-in ytdl hook can't be used for this: YouTube now returns stream URLs
/// that answer 403 until a few seconds after they're issued (yt-dlp's `available_at`),
/// and the hook opens them at once.
public struct YTDLP: Sendable {
    public let path: String
    /// A JavaScript runtime as `name:path` (e.g. `node:/usr/bin/node`), so yt-dlp can
    /// solve YouTube's stream challenge; without one some formats are missing.
    public let jsRuntime: String?
    /// The browser whose YouTube sign-in yt-dlp uses (yt-dlp's name, e.g. `chrome`), if any.
    public var cookiesFromBrowser: String?

    public init(path: String, jsRuntime: String? = nil) {
        self.path = path
        self.jsRuntime = jsRuntime
    }

    /// A stream URL for `videoId`, returned once YouTube will serve it.
    public func playableURL(videoId: String) async throws -> String {
        var args = ["-J", "--no-warnings", "--no-playlist", "-f", "bestaudio/best"]
        if let jsRuntime { args += ["--js-runtimes", jsRuntime] }
        if let cookiesFromBrowser { args += ["--cookies-from-browser", cookiesFromBrowser] }
        args.append("https://music.youtube.com/watch?v=\(videoId)")

        let (status, data, errors) = try await runProcess(path, args)
        guard status == 0 else {
            let message = errors.split(separator: "\n").last(where: { $0.contains("ERROR") }) ?? "exit \(status)"
            throw MPV.Failure(description: "yt-dlp: \(message)")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let url = json["url"] as? String
        else { throw MPV.Failure(description: "yt-dlp returned no stream for \(videoId)") }

        if let availableAt = json["available_at"] as? Double {
            let wait = Date(timeIntervalSince1970: availableAt).timeIntervalSinceNow
            if wait > 0 { try await Task.sleep(for: .seconds(wait + 0.25)) }
        }
        return url
    }
}

/// Runs `path` with `args` and returns its exit status, standard output and standard error.
public func runProcess(_ path: String, _ args: [String]) async throws -> (Int32, Data, String) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = args
    let out = Pipe(), err = Pipe()
    process.standardOutput = out
    process.standardError = err
    try process.run()

    // Drain both pipes at once so a chatty stderr can't block the process.
    async let output = Task.detached { out.fileHandleForReading.readDataToEndOfFile() }.value
    async let errors = Task.detached { err.fileHandleForReading.readDataToEndOfFile() }.value
    let (data, errorData) = await (output, errors)
    process.waitUntilExit()
    return (process.terminationStatus, data, String(decoding: errorData, as: UTF8.self))
}

/// A binary from ~/.local/bin (where standalone downloads go), else from PATH. ~/.local/bin
/// comes first: a yt-dlp there is the user's own, newer than the distribution's, and apps
/// opened from the desktop often don't have it on their PATH.
public func findExecutable(_ name: String) -> String? {
    let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    let dirs = ["\(home)/.local/bin"] + path.split(separator: ":").map(String.init) + userToolFolders(home: home)
    return dirs.map { "\($0)/\(name)" }.first { FileManager.default.isExecutableFile(atPath: $0) }
}

/// Where deno, Node (through nvm) and bun install themselves for one user, which shells add
/// to PATH but apps opened from the desktop don't see. nvm's newest Node first.
private func userToolFolders(home: String) -> [String] {
    let nvm = "\(home)/.nvm/versions/node"
    let nodes = ((try? FileManager.default.contentsOfDirectory(atPath: nvm)) ?? [])
        .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
        .map { "\(nvm)/\($0)/bin" }
    return ["\(home)/.deno/bin"] + nodes + ["\(home)/.bun/bin"]
}

/// yt-dlp with the first JavaScript runtime found (deno, node or bun), if yt-dlp is installed.
public func defaultYTDLP() -> YTDLP? {
    guard let path = findExecutable("yt-dlp") else { return nil }
    let runtime = ["deno", "node", "bun"].lazy
        .compactMap { name in findExecutable(name).map { "\(name):\($0)" } }.first
    return YTDLP(path: path, jsRuntime: runtime)
}
