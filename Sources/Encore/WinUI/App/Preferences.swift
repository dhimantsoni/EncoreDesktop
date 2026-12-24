//
//  Preferences.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import MPVPlayer
import WinUI
import YTMusicKit

/// Settings, laid out as Windows' own: sections of cards, each with an icon, what it does, and
/// its control on the right. Changes apply at once.
@MainActor
enum Preferences {
    static func make(ctx: Context) -> PageView {
        let model = ctx.model
        let scope = Scope()

        let account = Border()
        bind(scope, read: { (model.account, model.accountPhoto, model.signInMessage) }) { value, _ in
            let (name, photo, message) = value
            let button = name == nil
                ? W.button("Sign in", accent: true) { ctx.signIn() }
                : W.button("Sign out") { WebSignIn.signOut(model: model) }
            account.child = card(
                Artwork.avatar(photo, size: 40), name ?? "YouTube Music",
                message ?? (name == nil ? "Sign in on YouTube Music's own page to see your library."
                    : "Signed in to YouTube Music. Encore stays signed in until you sign out."),
                button)
        }

        let look = model.appearance
        let toggle = ToggleSwitch()
        toggle.isOn = look.roundArtists
        // Its own width leaves a gap beside the switch, for a longer label.
        toggle.minWidth = 0
        AutomationProperties.setName(toggle, "Round artist pictures")
        scope.keep(toggle)
        toggle.toggled.addHandler { [weak toggle] _, _ in
            MainActor.assumeIsolated {
                if let toggle { model.appearance.roundArtists = toggle.isOn }
            }
        }

        let check = W.button("Check for updates") { Task { await model.updateYTDLP() } }
        let state = W.label("", .caption, dim: true, lines: 4)
        bind(scope, read: { (model.ytdlpTool, model.ytdlpUpdate) }) { value, _ in
            let (tool, update) = value
            state.text = describe(tool, update)
            switch update {
            case .checking, .installing: check.isEnabled = false
            default: check.isEnabled = true
            }
        }
        let ytdlp = card(W.icon("\u{E896}", size: 20), "yt-dlp",
                         "Finds the songs' streams. Update it when songs stop playing.", check, extra: state)

        let content = W.vbox(spacing: 4, [
            heading("Account"), account,
            heading("Appearance"),
            card(W.icon("\u{E8B9}", size: 20), "Card size", "How large albums, playlists and artists show",
                 choice(scope, "Card size", Appearance.CardSize.allCases, selected: look.cardSize) {
                     model.appearance.cardSize = $0
                 }),
            card(W.icon("\u{E8A9}", size: 20), "Spacing", "The room between cards and rows",
                 choice(scope, "Spacing", Appearance.Density.allCases, selected: look.density) {
                     model.appearance.density = $0
                 }),
            card(W.icon("\u{E8FD}", size: 20), "Song shelves", "How shelves of songs show on Home",
                 choice(scope, "Song shelves", Appearance.SongShelfStyle.allCases, selected: look.songShelves) {
                     model.appearance.songShelves = $0
                 }),
            card(W.icon(Glyph.person, size: 20), "Round artist pictures", "Show artists in circles", toggle),
            heading("Playback"), ytdlp,
        ])
        // The cards stop growing at a width that's still easy to read across.
        let page = W.columns([(.fill, content)])
        page.columnDefinitions.getAt(0)?.maxWidth = 1000
        page.margin = W.pageInsets
        return PageView(title: "Settings", view: W.scroller(page), scope: scope)
    }

    private static func heading(_ title: String) -> TextBlock {
        let label = W.label(title, .strong)
        label.margin = W.insets(2, 20, 0, 4)
        return label
    }

    private static func card(_ icon: FrameworkElement, _ title: String, _ detail: String, _ control: FrameworkElement,
                             extra: UIElement? = nil) -> Border {
        let text = W.vbox(spacing: 2, [W.label(title), W.label(detail, .caption, dim: true, lines: 8)])
        if let extra { text.children.append(extra) }
        text.verticalAlignment = .center
        icon.verticalAlignment = .center
        icon.horizontalAlignment = .center
        control.verticalAlignment = .center
        let card = Border()
        card.child = W.columns(spacing: 16, [(.fixed(40), icon), (.fill, text), (.auto, control)])
        card.padding = W.insets(12, 12, 16, 13)
        card.minHeight = 68
        card.cornerRadius = W.corners(4)
        card.background = W.brush("CardBackgroundFillColorDefaultBrush")
        card.borderBrush = W.brush("CardStrokeColorDefaultBrush")
        card.borderThickness = W.insets(1, 1, 1, 1)
        return card
    }

    private static func choice<Option: Equatable & CustomStringConvertible>(
        _ scope: Scope, _ title: String, _ options: [Option], selected: Option, set: @escaping @MainActor (Option) -> Void
    ) -> ComboBox {
        let picker = ComboBox()
        picker.minWidth = 160
        AutomationProperties.setName(picker, title)
        options.forEach { picker.items.append($0.description) }
        picker.selectedIndex = Int32(options.firstIndex(of: selected) ?? 0)
        scope.keep(picker)
        picker.selectionChanged.addHandler { [weak picker] _, _ in
            MainActor.assumeIsolated {
                guard let picker else { return }
                let index = Int(picker.selectedIndex)
                if options.indices.contains(index) { set(options[index]) }
            }
        }
        return picker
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
        case .updated: return "\(version), updated from Settings"
        case .installed: return "\(version) on this computer: \(tool.path)"
        }
    }
}
