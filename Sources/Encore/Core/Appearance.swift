//
//  Appearance.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import Foundation

/// How the pages look, chosen in Preferences → Appearance. Saved as appearance.json.
struct Appearance: Codable, Equatable, Sendable {
    enum CardSize: String, Codable, CaseIterable, CustomStringConvertible, Sendable {
        case small, medium, large

        /// Artwork width and height of a card.
        var points: Double {
            switch self {
            case .small: 128
            case .medium: 164
            case .large: 208
            }
        }

        var description: String { rawValue.capitalized }
    }

    enum Density: String, Codable, CaseIterable, CustomStringConvertible, Sendable {
        case compact, comfortable, spacious

        /// Gap between cards and shelves.
        var spacing: Int {
            switch self {
            case .compact: 10
            case .comfortable: 18
            case .spacious: 28
            }
        }

        /// Artwork size in song rows.
        var rowArtwork: Double {
            switch self {
            case .compact: 36
            case .comfortable: 44
            case .spacious: 52
            }
        }

        var description: String { rawValue.capitalized }
    }

    /// How shelves of songs (Quick picks, Listen again) show.
    enum SongShelfStyle: String, Codable, CaseIterable, CustomStringConvertible, Sendable {
        /// Columns of rows, as music.youtube.com shows them.
        case rows
        /// Cards, like albums and playlists.
        case cards

        var description: String { self == .rows ? "Rows" : "Cards" }
    }

    var cardSize = CardSize.medium
    var density = Density.comfortable
    var songShelves = SongShelfStyle.rows
    /// Round artist pictures, as YouTube Music shows them.
    var roundArtists = true

    private static var file: URL { SignInStore.configFolder.appendingPathComponent("appearance.json") }

    static func load() -> Appearance {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Appearance.self, from: $0) } ?? Appearance()
    }

    func save() {
        try? FileManager.default.createDirectory(at: SignInStore.configFolder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: Self.file, options: .atomic)
    }
}
