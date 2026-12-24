//
//  EncoreApp.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import DefaultBackend
import Foundation
import SwiftCrossUI
import YTMusicKit

@main
struct EncoreApp: App {
    @State var model = AppModel()

    var body: some Scene {
        WindowGroup("Encore") {
            VStack(spacing: 0) {
                AccountBar(model: model)
                Divider()
                SearchView(model: model)
                Divider()
                PlayerBar(model: model)
            }
        }
        .defaultSize(width: 960, height: 680)
    }
}

/// Sign in with a browser's YouTube Music sign-in, or the signed-in account.
struct AccountBar: View {
    var model: AppModel  // observed by EncoreApp
    @Environment(\.openURL) var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if let account = model.account {
                    Text("Signed in as \(account)")
                    Spacer()
                    Button("Liked songs") { Task { await model.showLikedSongs() } }
                    Button("Sign out") { model.signOut() }
                } else if model.browsers.isEmpty {
                    Text("Sign-in needs Chrome, Firefox, Chromium, Brave, Edge or Vivaldi.")
                        .foregroundColor(.gray)
                } else {
                    Text("Sign in with")
                    Picker(of: model.browsers, selection: model.$chosenBrowser)
                    if model.waitingForBrowser {
                        Button("Open YouTube Music") {
                            openURL(URL(string: "https://music.youtube.com/")!)
                        }
                        Button("Cancel") { model.cancelSignIn() }
                    } else {
                        Button("Sign in") { Task { await model.signInWithBrowser() } }
                    }
                    Spacer()
                }
            }
            if let message = model.signInMessage {
                Text(message).foregroundColor(.gray)
            }
        }
        .padding()
    }
}

struct SearchView: View {
    var model: AppModel  // observed by EncoreApp

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Search songs", text: model.$query)
                Button("Search") {
                    Task { await model.search() }
                }
            }
            if let status = model.status {
                Text(status).foregroundColor(.gray)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(model.results.enumerated()), id: \.element.videoId) { index, track in
                        TrackRow(track: track, isPlaying: model.nowPlaying?.videoId == track.videoId) {
                            model.play(model.results, from: index)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct TrackRow: View {
    var track: Track
    var isPlaying: Bool
    var onPlay: () -> Void

    var body: some View {
        HStack {
            Button(isPlaying ? "♪" : "▶") { onPlay() }
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                Text(track.artists.map(\.name).joined(separator: ", "))
                    .foregroundColor(.gray)
            }
            Spacer()
            Text(formatTime(track.duration ?? 0)).foregroundColor(.gray)
        }
    }
}

struct PlayerBar: View {
    var model: AppModel  // observed by EncoreApp

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.nowPlaying?.title ?? "Nothing playing")
                if let track = model.nowPlaying {
                    Text(track.artists.map(\.name).joined(separator: ", ")).foregroundColor(.gray)
                }
            }
            .frame(width: 260, alignment: .leading)

            Button("⏮") { model.previous() }
            Button(model.isPaused ? "▶" : "⏸") { model.togglePause() }
            Button("⏭") { model.next() }

            Text(formatTime(model.position))
            Slider(
                value: Binding(get: { model.position }, set: { model.seek(to: $0) }),
                in: 0...max(model.duration, 1)
            )
            Text(formatTime(model.duration))
        }
        .padding()
        .disabled(model.nowPlaying == nil)
    }
}
