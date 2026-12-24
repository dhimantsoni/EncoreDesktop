//
//  AppModel+Tools.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import Foundation
import MPVPlayer

/// Checking for and installing a newer yt-dlp, from Preferences.
enum ToolUpdate: Equatable, Sendable {
    case idle
    case checking
    case installing(String)
    case upToDate(String)
    case updated(String)
    case failed(String)
}

extension AppModel {
    /// Installs the latest yt-dlp when it's newer than the one in use, then uses it for
    /// playback and sign-in.
    @MainActor
    func updateYTDLP() async {
        switch ytdlpUpdate {
        case .checking, .installing: return
        default: break
        }
        ytdlpUpdate = .checking
        do {
            let latest = try await Tools.latestYTDLP()
            if let current = ytdlpTool?.version, current >= latest {
                ytdlpUpdate = .upToDate(current)
                return
            }
            ytdlpUpdate = .installing(latest)
            try await Tools.installYTDLP(latest)
            let browser = ytdlp?.cookiesFromBrowser
            ytdlp = defaultYTDLP()
            ytdlp?.cookiesFromBrowser = browser
            ytdlpTool = Tools.ytdlp
            signIn.use(ytdlpPath: ytdlp?.path)
            ytdlpUpdate = .updated(latest)
        } catch {
            ytdlpUpdate = .failed("\(error)")
        }
    }
}
