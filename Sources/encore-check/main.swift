//
//  main.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

// Dev check: search YouTube Music and play the top song through libmpv, printing
// player events. `swift run encore-check "query" [seconds]`
import Foundation
import MPVPlayer
import YTMusicKit

let args = CommandLine.arguments
let query = args.count > 1 ? args[1] : "daft punk one more time"
let seconds = args.count > 2 ? Double(args[2]) ?? 15 : 15

let page = try await YTMusic().search(query, filter: .songs)
let tracks = page.items.compactMap { if case .song(let t) = $0 { t } else { nil } }
guard tracks.count >= 2 else { print("found \(tracks.count) songs"); exit(1) }
print("found \(tracks.count) songs; playing \(tracks[0].title) [\(tracks[0].videoId)], then \(tracks[1].title) [\(tracks[1].videoId)]")

guard let ytdlp = defaultYTDLP() else { print("yt-dlp not found"); exit(1) }
print("yt-dlp runtime: \(ytdlp.jsRuntime ?? "none")")
let player = try MPV()
player.onEvent = { event in
    if case .position(let p) = event, p.truncatingRemainder(dividingBy: 1) > 0.1 { return }
    print(event)
}
try player.setVolume(0)
let start = Date()
try player.play(try await ytdlp.playableURL(videoId: tracks[0].videoId))
print("first track resolved in \(Int(Date().timeIntervalSince(start)))s")
try player.append(try await ytdlp.playableURL(videoId: tracks[1].videoId))
try await Task.sleep(for: .seconds(seconds))
try player.next()
try await Task.sleep(for: .seconds(6))
print("done")
