//
//  Preferences.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw

// libadwaita preference rows, as GNOME Settings shows them.

@MainActor
enum Pref {
    static func group(_ title: String, _ description: String? = nil, _ rows: [Obj]) -> Obj {
        let g = obj(adw_preferences_group_new())
        adw_preferences_group_set_title(c(g), title)
        if let description { adw_preferences_group_set_description(c(g), description) }
        for row in rows { adw_preferences_group_add(c(g), c(row)) }
        return g
    }

    /// A title and subtitle with controls at the end.
    static func row(_ title: String, _ subtitle: String? = nil, suffix: [Obj] = []) -> Obj {
        let r = obj(adw_action_row_new())
        adw_preferences_row_set_title(c(r), title)
        if let subtitle { adw_action_row_set_subtitle(c(r), subtitle) }
        for widget in suffix {
            W.align(widget, v: GTK_ALIGN_CENTER)
            adw_action_row_add_suffix(c(r), c(widget))
        }
        return r
    }

    /// A drop-down of `options`, calling `changed` with the index picked.
    static func choice(_ title: String, _ subtitle: String? = nil, options: [String], selected: Int,
                       changed: @escaping @MainActor (Int) -> Void) -> Obj {
        let r = obj(adw_combo_row_new())
        adw_preferences_row_set_title(c(r), title)
        if let subtitle { adw_action_row_set_subtitle(c(r), subtitle) }
        let list = obj(gtk_string_list_new(nil))
        for option in options { gtk_string_list_append(c(list), option) }
        adw_combo_row_set_model(c(r), c(list))
        g_object_unref(list)
        adw_combo_row_set_selected(c(r), guint(max(selected, 0)))
        on(r, "notify::selected") { (_: Obj?) in changed(Int(adw_combo_row_get_selected(c(r)))) }
        return r
    }

    static func toggle(_ title: String, _ subtitle: String? = nil, isOn: Bool,
                       changed: @escaping @MainActor (Bool) -> Void) -> Obj {
        let r = obj(adw_switch_row_new())
        adw_preferences_row_set_title(c(r), title)
        if let subtitle { adw_action_row_set_subtitle(c(r), subtitle) }
        adw_switch_row_set_active(c(r), gbool(isOn))
        on(r, "notify::active") { (_: Obj?) in changed(adw_switch_row_get_active(c(r)) != 0) }
        return r
    }
}
