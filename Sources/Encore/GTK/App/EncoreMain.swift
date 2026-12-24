//
//  EncoreMain.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw

/// Starts libadwaita, with Swift's main queue running inside GTK's main loop.
@main
@MainActor
enum EncoreMain {
    private static var window: MainWindow?

    static func main() {
        encore_attach_main_queue()
        let app = obj(adw_application_new("io.github.dhimantsoni.Encore", GApplicationFlags(rawValue: 0)))
        on(app, "activate") {
            if let window {
                gtk_window_present(c(window.window))
                return
            }
            Style.load()
            window = MainWindow(app: app)
        }
        let status = g_application_run(c(app), CommandLine.argc, CommandLine.unsafeArgv)
        g_object_unref(app)
        exit(status)
    }
}
