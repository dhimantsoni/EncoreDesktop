//
//  ToolsTests.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

#if os(Windows)
    import Foundation
    import Testing
    import WinSDK
    @testable import MPVPlayer

    struct ToolsTests {
        /// Downloads yt-dlp, so it only runs with ENCORE_NETWORK_TESTS set.
        @Test(.enabled(if: ProcessInfo.processInfo.environment["ENCORE_NETWORK_TESTS"] != nil))
        func installsAnUpdateTwice() async throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("encore-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: folder) }
            _putenv_s("LOCALAPPDATA", folder.path)
            #expect(Tools.updatesFolder.path.contains(folder.lastPathComponent))
            // The second replaces the first.
            for _ in 1...2 { try await Tools.installYTDLP("2026.12.12") }
            let tool = try #require(Tools.ytdlp)
            #expect(tool.source == .updated)
            let (status, output, _) = try await runProcess(tool.path, ["--version"])
            #expect(status == 0)
            #expect(String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "2026.12.12")
        }
    }
#endif
