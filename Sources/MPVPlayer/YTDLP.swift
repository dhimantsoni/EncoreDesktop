//
//  YTDLP.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import Foundation
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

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
    /// - Parameter usual: Skip the quicker way, whose stream YouTube sometimes turns down.
    public func playableURL(videoId: String, usual: Bool = false) async throws -> String {
        // Asking as one YouTube app takes about half as long as yt-dlp's usual mix of them, for
        // the same audio. It works signed out only, and not for every video, so then ask as usual.
        if !usual, cookiesFromBrowser == nil,
           let url = try? await playableURL(videoId, ["--extractor-args", "youtube:player_client=visionos"]),
           await !isRefused(url) {
            return url
        }
        return try await playableURL(videoId, [])
    }

    /// Now and then YouTube hands out a stream it then answers with 403. Asking first takes half
    /// a second; finding out from mpv takes longer.
    private func isRefused(_ stream: String) async -> Bool {
        guard let url = URL(string: stream) else { return true }
        var request = URLRequest(url: url, timeoutInterval: 3)
        request.httpMethod = "HEAD"
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 403
    }

    /// Runs yt-dlp once, which gets its files into Windows' cache, so the first song starts sooner.
    public func warmUp() async { _ = try? await runProcess(path, ["--version"]) }

    private func playableURL(_ videoId: String, _ options: [String]) async throws -> String {
        var args = ["-J", "--no-warnings", "--no-playlist", "-f", "bestaudio/best"] + options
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
    #if os(Windows)
        return try await WindowsProcess.run(path, args)
    #else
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
    #endif
}

/// A binary from ~/.local/bin (where standalone downloads go), else from PATH. ~/.local/bin
/// comes first: a yt-dlp there is the user's own, newer than the distribution's, and apps
/// opened from the desktop often don't have it on their PATH.
public func findExecutable(_ name: String) -> String? {
    let env = ProcessInfo.processInfo.environment
    #if os(Windows)
        // Windows names it "Path", and environment names are case-insensitive there.
        let path = env.first { $0.key.uppercased() == "PATH" }?.value ?? ""
        let separator: Character = ";"
    #else
        let path = env["PATH"] ?? ""
        let separator: Character = ":"
    #endif
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    let dirs = ["\(home)/.local/bin"] + path.split(separator: separator).map(String.init) + userToolFolders(home: home)
    return dirs.map { "\($0)/\(executableName(name))" }.first { FileManager.default.isExecutableFile(atPath: $0) }
}

/// The file name of the program `name`: with .exe on Windows.
func executableName(_ name: String) -> String {
    #if os(Windows)
        "\(name).exe"
    #else
        name
    #endif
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

/// yt-dlp and a JavaScript runtime, as `Tools` picks them, if there's a yt-dlp at all.
public func defaultYTDLP() -> YTDLP? {
    guard let tool = Tools.ytdlp else { return nil }
    return YTDLP(path: tool.path, jsRuntime: Tools.jsRuntime)
}
