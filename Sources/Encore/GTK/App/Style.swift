//
//  Style.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw

/// Encore's touches on top of Adwaita: rounded artwork, cards, chips and the player bar.
/// Colours come from the theme, so light, dark and the accent colour follow the desktop.
@MainActor
enum Style {
    static func load() {
        let provider = obj(gtk_css_provider_new())
        gtk_css_provider_load_from_string(c(provider), css)
        gtk_style_context_add_provider_for_display(
            gdk_display_get_default(), c(provider), guint(GTK_STYLE_PROVIDER_PRIORITY_APPLICATION))
    }

    private static let css = """
        .artwork {
            border-radius: 10px;
            background-color: alpha(currentColor, 0.08);
        }
        .artwork.round { border-radius: 9999px; }
        .liked-artwork {
            border-radius: 10px;
            background-image: linear-gradient(135deg, #7c6cf2, #e15aa8);
            color: white;
        }

        .card-button {
            padding: 8px;
            border-radius: 14px;
        }
        .card-title { font-weight: 600; }

        .track-row {
            padding: 6px 10px;
            border-radius: 10px;
        }
        .track-row.now-playing .track-title {
            color: var(--accent-color);
            font-weight: 700;
        }

        .chip {
            border-radius: 9999px;
            padding: 4px 16px;
        }
        .chip.selected {
            background-color: var(--accent-bg-color);
            color: var(--accent-fg-color);
        }

        /* Lyrics */
        .lyrics-panel {
            border-left: 1px solid var(--border-color);
            background-color: var(--sidebar-bg-color);
        }
        .lyric-line {
            padding: 4px 8px;
            border-radius: 10px;
        }
        .lyric-line label {
            font-size: 1.3em;
            font-weight: 700;
            opacity: 0.4;
            transition: opacity 200ms ease;
        }
        .lyric-line.current label { opacity: 1; }
        .lyrics-text { font-size: 1.1em; line-height: 1.5; }

        /* Player bar */
        .player-bar { padding: 6px 16px 4px; }
        .now-title { font-weight: 700; }
        .transport-button {
            min-width: 30px;
            min-height: 30px;
        }
        .play-button {
            min-width: 36px;
            min-height: 36px;
            background-color: var(--accent-bg-color);
            color: var(--accent-fg-color);
        }
        .play-button:hover { filter: brightness(1.1); }
        /* Slim sliders whose knob shows on hover. */
        .progress scale { padding: 2px 0; }
        .progress scale trough {
            min-height: 4px;
            border-radius: 2px;
        }
        .progress scale highlight { border-radius: 2px; }
        .progress scale slider {
            min-width: 12px;
            min-height: 12px;
            margin: -5px;
            opacity: 0;
            transition: opacity 150ms ease;
        }
        .progress scale:hover slider { opacity: 1; }
        """
}
