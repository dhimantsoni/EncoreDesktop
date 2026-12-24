//
//  EncoreMain.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw
import Foundation

/// Starts libadwaita, with Swift's main queue running inside GTK's main loop.
@main
@MainActor
enum EncoreMain {
    /// The app's id: also its D-Bus name, its icon's name and its launcher's file name.
    static let appID = "io.github.dhimantsoni.Encore"
    private static var window: MainWindow?

    static func main() {
        encore_attach_main_queue()
        let app = obj(adw_application_new(appID, GApplicationFlags(rawValue: 0)))
        on(app, "activate") {
            if let window {
                gtk_window_present(c(window.window))
                return
            }
            Style.load()
            EncoreMain.useIcon()
            window = MainWindow(app: app)
        }
        let status = g_application_run(c(app), CommandLine.argc, CommandLine.unsafeArgv)
        g_object_unref(app)
        exit(status)
    }

    /// Windows and dialogs use Encore's icon: installed by scripts/install.sh, or straight
    /// from the checkout's data/icons when run with `swift run`.
    private static func useIcon() {
        let checkout = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("data/icons")
        if FileManager.default.fileExists(atPath: checkout.path),
           let display = gdk_display_get_default() {
            gtk_icon_theme_add_search_path(gtk_icon_theme_get_for_display(display), checkout.path)
        }
        gtk_window_set_default_icon_name(appID)
    }
}
