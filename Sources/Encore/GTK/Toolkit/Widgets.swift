//
//  Widgets.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw

// Small builders over GTK's C API, so pages read as layout rather than C calls.

@MainActor
enum W {
    static func vbox(spacing: Int32 = 0, _ children: [Obj] = []) -> Obj {
        box(GTK_ORIENTATION_VERTICAL, spacing, children)
    }

    static func hbox(spacing: Int32 = 0, _ children: [Obj] = []) -> Obj {
        box(GTK_ORIENTATION_HORIZONTAL, spacing, children)
    }

    private static func box(_ orientation: GtkOrientation, _ spacing: Int32, _ children: [Obj]) -> Obj {
        let b = obj(gtk_box_new(orientation, spacing))
        for child in children { append(b, child) }
        return b
    }

    static func append(_ box: Obj, _ child: Obj) { gtk_box_append(c(box), c(child)) }

    static func removeAll(_ box: Obj) {
        while let child = gtk_widget_get_first_child(c(box)) {
            gtk_box_remove(c(box), child)
        }
    }

    /// A left-aligned label that ends in "…" when it doesn't fit.
    static func label(_ text: String, _ classes: String..., lines: Int32 = 1) -> Obj {
        let l = obj(gtk_label_new(text))
        gtk_label_set_xalign(c(l), 0)
        gtk_label_set_ellipsize(c(l), PANGO_ELLIPSIZE_END)
        if lines > 1 {
            gtk_label_set_wrap(c(l), 1)
            gtk_label_set_wrap_mode(c(l), PANGO_WRAP_WORD_CHAR)
            gtk_label_set_lines(c(l), lines)
        } else {
            gtk_label_set_single_line_mode(c(l), 1)
        }
        for name in classes { addClass(l, name) }
        return l
    }

    static func setText(_ label: Obj, _ text: String) { gtk_label_set_text(c(label), text) }

    static func button(_ text: String, _ classes: String..., action: @escaping @MainActor () -> Void) -> Obj {
        let b = obj(gtk_button_new_with_label(text))
        for name in classes { addClass(b, name) }
        on(b, "clicked", action)
        return b
    }

    static func iconButton(_ icon: String, tooltip: String, _ classes: String...,
                           action: @escaping @MainActor () -> Void) -> Obj {
        let b = obj(gtk_button_new_from_icon_name(icon))
        gtk_widget_set_tooltip_text(c(b), tooltip)
        for name in classes { addClass(b, name) }
        on(b, "clicked", action)
        return b
    }

    /// A flat button around any content: cards and song rows.
    static func clickable(_ content: Obj, _ classes: String..., action: @escaping @MainActor () -> Void) -> Obj {
        let b = obj(gtk_button_new())
        gtk_button_set_child(c(b), c(content))
        addClass(b, "flat")
        for name in classes { addClass(b, name) }
        on(b, "clicked", action)
        return b
    }

    static func icon(_ name: String) -> Obj { obj(gtk_image_new_from_icon_name(name)) }

    static func spinner() -> Obj {
        let s = obj(adw_spinner_new())
        gtk_widget_set_size_request(c(s), 32, 32)
        gtk_widget_set_halign(c(s), GTK_ALIGN_CENTER)
        return s
    }

    /// Scrolls vertically (`vertical`) or sideways, sized to its content the other way.
    static func scroller(_ child: Obj, vertical: Bool = true) -> Obj {
        let s = obj(gtk_scrolled_window_new())
        if vertical {
            gtk_scrolled_window_set_policy(c(s), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC)
            gtk_widget_set_vexpand(c(s), 1)
        } else {
            gtk_scrolled_window_set_policy(c(s), GTK_POLICY_AUTOMATIC, GTK_POLICY_NEVER)
            gtk_scrolled_window_set_propagate_natural_height(c(s), 1)
        }
        gtk_scrolled_window_set_child(c(s), c(child))
        return s
    }

    /// An empty-page message: icon, title and description.
    static func status(_ title: String, _ description: String? = nil, icon: String? = nil) -> Obj {
        let s = obj(adw_status_page_new())
        adw_status_page_set_title(c(s), title)
        if let description { adw_status_page_set_description(c(s), description) }
        if let icon { adw_status_page_set_icon_name(c(s), icon) }
        gtk_widget_set_vexpand(c(s), 1)
        return s
    }

    static func addClass(_ w: Obj, _ name: String) { gtk_widget_add_css_class(c(w), name) }

    static func setClass(_ w: Obj, _ name: String, _ on: Bool) {
        if on { gtk_widget_add_css_class(c(w), name) } else { gtk_widget_remove_css_class(c(w), name) }
    }

    static func setVisible(_ w: Obj, _ visible: Bool) { gtk_widget_set_visible(c(w), gbool(visible)) }

    static func margins(_ w: Obj, _ all: Int32) { margins(w, top: all, bottom: all, start: all, end: all) }

    static func margins(_ w: Obj, top: Int32 = 0, bottom: Int32 = 0, start: Int32 = 0, end: Int32 = 0) {
        gtk_widget_set_margin_top(c(w), top)
        gtk_widget_set_margin_bottom(c(w), bottom)
        gtk_widget_set_margin_start(c(w), start)
        gtk_widget_set_margin_end(c(w), end)
    }

    static func size(_ w: Obj, width: Int32 = -1, height: Int32 = -1) {
        gtk_widget_set_size_request(c(w), width, height)
    }

    static func expand(_ w: Obj, h: Bool = false, v: Bool = false) {
        gtk_widget_set_hexpand(c(w), gbool(h))
        gtk_widget_set_vexpand(c(w), gbool(v))
    }

    static func align(_ w: Obj, h: GtkAlign? = nil, v: GtkAlign? = nil) {
        if let h { gtk_widget_set_halign(c(w), h) }
        if let v { gtk_widget_set_valign(c(w), v) }
    }

    /// A content-pane page: header bar (with the back button when pushed) over `content`.
    static func page(_ title: String, _ content: Obj, tag: String? = nil) -> Obj {
        let toolbar = obj(adw_toolbar_view_new())
        adw_toolbar_view_add_top_bar(c(toolbar), gtk_widget_cast(adw_header_bar_new()))
        adw_toolbar_view_set_content(c(toolbar), c(content))
        let page = obj(adw_navigation_page_new(c(toolbar), title))
        if let tag { adw_navigation_page_set_tag(c(page), tag) }
        return page
    }
}

/// adw_*_new() returns GtkWidget*; some setters want GtkWidget* typed explicitly.
@inline(__always) func gtk_widget_cast(_ p: UnsafeMutablePointer<GtkWidget>?) -> UnsafeMutablePointer<GtkWidget>? { p }
