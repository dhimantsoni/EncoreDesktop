//
//  PreferencesDialog.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import MPVPlayer
import YTMusicKit

/// Preferences: your account (sign-in through a browser) and how the pages look.
@MainActor
enum PreferencesDialog {
    static func present(over window: Obj, ctx: Context) {
        let model = ctx.model
        let prefs = obj(adw_preferences_page_new())
        adw_preferences_page_set_title(c(prefs), "General")
        adw_preferences_page_set_icon_name(c(prefs), "preferences-system-symbolic")

        // The account group changes with the sign-in state, so it's rebuilt in a holder.
        let account = W.vbox()
        let accountGroup = obj(adw_preferences_group_new())
        adw_preferences_group_add(c(accountGroup), c(account))
        adw_preferences_page_add(c(prefs), c(accountGroup))
        bind(account, read: {
            (model.account, model.browsers.map(\.name), model.chosenBrowser?.name,
             model.waitingForBrowser, model.signInMessage, model.signIn.browser?.name, model.accountPhoto)
        }) { name, browsers, chosen, waiting, message, signedInWith, photo in
            W.removeAll(account)
            W.append(account, accountRows(model: model, name: name, browsers: browsers, chosen: chosen,
                                          waiting: waiting, message: message, signedInWith: signedInWith,
                                          photo: photo))
        }

        let look = model.appearance
        let appearance = Pref.group("Appearance", nil, [
            Pref.choice("Card size", "Albums, playlists and artists on Home and in your library.",
                        options: Appearance.CardSize.allCases.map(\.description),
                        selected: Appearance.CardSize.allCases.firstIndex(of: look.cardSize) ?? 1) {
                model.appearance.cardSize = Appearance.CardSize.allCases[$0]
            },
            Pref.choice("Spacing", "Room between cards, shelves and rows.",
                        options: Appearance.Density.allCases.map(\.description),
                        selected: Appearance.Density.allCases.firstIndex(of: look.density) ?? 1) {
                model.appearance.density = Appearance.Density.allCases[$0]
            },
            Pref.choice("Song shelves", "Quick picks and other shelves of songs.",
                        options: Appearance.SongShelfStyle.allCases.map(\.description),
                        selected: Appearance.SongShelfStyle.allCases.firstIndex(of: look.songShelves) ?? 0) {
                model.appearance.songShelves = Appearance.SongShelfStyle.allCases[$0]
            },
            Pref.toggle("Round artist pictures", "As YouTube Music shows them.", isOn: look.roundArtists) {
                model.appearance.roundArtists = $0
            },
        ])
        adw_preferences_page_add(c(prefs), c(appearance))
        adw_preferences_page_add(c(prefs), c(toolsGroup(model)))

        let dialog = obj(adw_preferences_dialog_new())
        adw_preferences_dialog_add(c(dialog), c(prefs))
        adw_dialog_present(c(dialog), c(window))
    }

    private static func accountRows(model: AppModel, name: String?, browsers: [String], chosen: String?,
                                    waiting: Bool, message: String?, signedInWith: String?,
                                    photo: [Thumbnail]) -> Obj {
        var rows: [Obj] = []
        if let name {
            let row = Pref.row("Signed in as \(name)",
                               "Your YouTube Music sign-in from \(signedInWith ?? "your browser"), kept fresh by the browser.",
                               suffix: [W.button("Sign out") { model.signOut() }])
            adw_action_row_add_prefix(c(row), c(Artwork.avatar(name: name, photo: photo, size: 40)))
            rows.append(row)
        } else if browsers.isEmpty {
            rows.append(Pref.row("No browser to sign in with",
                                 "Sign-in needs Chrome, Firefox, Chromium, Brave, Edge or Vivaldi."))
        } else {
            rows.append(Pref.choice("Sign in with", "Encore uses that browser profile's YouTube Music sign-in. It keeps no copy of it.",
                                    options: browsers, selected: chosen.flatMap(browsers.firstIndex(of:)) ?? 0) {
                model.chosenBrowser = model.browsers[$0]
            })
            if waiting {
                rows.append(Pref.row("Waiting for you to sign in", "Sign in to YouTube Music in that browser.", suffix: [
                    W.button("Open YouTube Music") {
                        gtk_uri_launcher_launch(c(obj(gtk_uri_launcher_new("https://music.youtube.com/"))),
                                                nil, nil, nil, nil)
                    },
                    W.button("Cancel") { model.cancelSignIn() },
                ]))
            } else {
                rows.append(Pref.row("Sign in", suffix: [
                    W.button("Sign in", "suggested-action") { Task { await model.signInWithBrowser() } },
                ]))
            }
        }
        if let message {
            rows.append(Pref.row(message))
        }
        return Pref.group("Account", nil, rows)
    }

    /// yt-dlp: which one Encore runs, and updating it when YouTube changes.
    private static func toolsGroup(_ model: AppModel) -> Obj {
        let check = W.button("Check for updates") { Task { await model.updateYTDLP() } }
        let spinner = W.spinner()
        let row = Pref.row("yt-dlp", suffix: [spinner, check])
        bind(row, read: { (model.ytdlpTool, model.ytdlpUpdate) }) { tool, update in
            let busy: Bool
            switch update {
            case .checking, .installing: busy = true
            default: busy = false
            }
            W.setVisible(spinner, busy)
            gtk_widget_set_sensitive(c(check), gbool(!busy))
            adw_action_row_set_subtitle(c(row), Self.describe(tool, update))
        }
        return Pref.group("yt-dlp", "Finds the songs' streams. YouTube changes often, so update it when songs stop playing or signing in fails.", [row])
    }

    private static func describe(_ tool: Tools.Tool?, _ update: ToolUpdate) -> String {
        switch update {
        case .checking: return "Checking for a newer yt-dlp…"
        case .installing(let version): return "Installing \(version)…"
        case .upToDate(let version): return "\(version) is the latest."
        case .updated(let version): return "Updated to \(version)."
        case .failed(let message): return message
        case .idle: break
        }
        guard let tool else { return "Not found." }
        let version = tool.version ?? "Installed"
        switch tool.source {
        case .bundled: return "\(version), came with Encore"
        case .updated: return "\(version), updated from Preferences"
        case .installed: return "\(version) on this computer: \(tool.path)"
        }
    }
}
