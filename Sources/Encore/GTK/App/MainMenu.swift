//
//  MainMenu.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw

/// The main menu at the top of the sidebar, as Nautilus has it: Preferences, Keyboard
/// Shortcuts and About.
@MainActor
enum MainMenu {
    static func make(app: Obj, window: Obj, ctx: Context) -> Obj {
        action("preferences", in: app, shortcut: "<Control>comma") {
            PreferencesDialog.present(over: window, ctx: ctx)
        }
        action("about", in: app) { about(over: window) }
        action("shortcuts", in: app, shortcut: "<Control>question") { shortcuts(over: window) }
        action("quit", in: app, shortcut: "<Control>q") { g_application_quit(c(app)) }

        let menu = obj(g_menu_new())
        let main = obj(g_menu_new())
        g_menu_append(c(main), "_Preferences", "app.preferences")
        g_menu_append(c(main), "_Keyboard Shortcuts", "app.shortcuts")
        g_menu_append(c(main), "_About Encore", "app.about")
        g_menu_append_section(c(menu), nil, c(main))

        let button = obj(gtk_menu_button_new())
        gtk_menu_button_set_icon_name(c(button), "open-menu-symbolic")
        gtk_menu_button_set_menu_model(c(button), c(menu))
        gtk_menu_button_set_primary(c(button), 1)
        gtk_widget_set_tooltip_text(c(button), "Main Menu")
        g_object_unref(main)
        g_object_unref(menu)
        return button
    }

    private static func action(_ name: String, in app: Obj, shortcut: String? = nil,
                               _ run: @escaping @MainActor () -> Void) {
        let action = obj(g_simple_action_new(name, nil))
        on(action, "activate") { (_: Obj?) in run() }
        g_action_map_add_action(c(app), c(action))
        g_object_unref(action)
        if let shortcut {
            shortcut.withCString { accel in
                var accels: [UnsafePointer<CChar>?] = [accel, nil]
                gtk_application_set_accels_for_action(c(app), "app.\(name)", &accels)
            }
        }
    }

    private static func shortcuts(over window: Obj) {
        let dialog = obj(adw_shortcuts_dialog_new())
        let general = obj(adw_shortcuts_section_new(nil))
        for (title, accel) in [("Preferences", "<Control>comma"), ("Keyboard shortcuts", "<Control>question"),
                               ("Quit", "<Control>q")] {
            adw_shortcuts_section_add(c(general), adw_shortcuts_item_new(title, accel))
        }
        adw_shortcuts_dialog_add(c(dialog), c(general))
        adw_dialog_present(c(dialog), c(window))
    }

    private static func about(over window: Obj) {
        let about = obj(adw_about_dialog_new())
        adw_about_dialog_set_application_name(c(about), "Encore")
        adw_about_dialog_set_application_icon(c(about), EncoreMain.appID)
        adw_about_dialog_set_developer_name(c(about), "Dhimant Soni")
        adw_about_dialog_set_version(c(about), "0.3.0-beta.2")
        adw_about_dialog_set_comments(c(about), "A YouTube Music player for Linux.")
        adw_about_dialog_set_website(c(about), "https://github.com/dhimantsoni/EncoreDesktop")
        adw_dialog_present(c(about), c(window))
    }
}
