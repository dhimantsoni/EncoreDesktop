//
//  shim.h
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

// GTK 4 and libadwaita for Swift, plus the few things Swift can't call directly:
// signal handlers (GCallback casts) and the Swift main queue inside GLib's main loop.

#pragma once

#include <adwaita.h>
#include <glib-unix.h>
#include <sys/eventfd.h>

// MARK: Signals

/// Handlers by shape: (instance, data), (instance, pointer, data), (instance, int, data),
/// and GtkRange's change-value (instance, scroll type, value, data) -> handled.
typedef void (*EncoreHandler)(gpointer instance, gpointer data);
typedef void (*EncorePointerHandler)(gpointer instance, gpointer arg, gpointer data);
typedef void (*EncoreIntHandler)(gpointer instance, gint arg, gpointer data);
typedef gboolean (*EncoreRangeHandler)(gpointer instance, gint scroll, gdouble value, gpointer data);

static inline gulong encore_connect(gpointer instance, const char *signal, EncoreHandler handler,
                                    gpointer data, GClosureNotify release) {
    return g_signal_connect_data(instance, signal, G_CALLBACK(handler), data, release, 0);
}

static inline gulong encore_connect_pointer(gpointer instance, const char *signal,
                                            EncorePointerHandler handler, gpointer data,
                                            GClosureNotify release) {
    return g_signal_connect_data(instance, signal, G_CALLBACK(handler), data, release, 0);
}

static inline gulong encore_connect_int(gpointer instance, const char *signal, EncoreIntHandler handler,
                                        gpointer data, GClosureNotify release) {
    return g_signal_connect_data(instance, signal, G_CALLBACK(handler), data, release, 0);
}

static inline gulong encore_connect_range(gpointer instance, const char *signal,
                                          EncoreRangeHandler handler, gpointer data,
                                          GClosureNotify release) {
    return g_signal_connect_data(instance, signal, G_CALLBACK(handler), data, release, 0);
}

// MARK: Swift's main queue

// libdispatch's hooks for a run loop it doesn't own (CoreFoundation uses the same two).
extern int _dispatch_get_main_queue_handle_4CF(void);
extern void _dispatch_main_queue_callback_4CF(void *message);

static gboolean encore_drain_main_queue(gint fd, GIOCondition condition, gpointer data) {
    eventfd_t count;
    eventfd_read(fd, &count);
    _dispatch_main_queue_callback_4CF(NULL);
    return G_SOURCE_CONTINUE;
}

/// Run work queued for Swift's main actor (and DispatchQueue.main) as soon as it's queued,
/// from GLib's main loop.
static inline void encore_attach_main_queue(void) {
    g_unix_fd_add(_dispatch_get_main_queue_handle_4CF(), G_IO_IN, encore_drain_main_queue, NULL);
    // Anything queued before the loop started.
    _dispatch_main_queue_callback_4CF(NULL);
}

// MARK: D-Bus (MPRIS media controls)

/// A{sv} dictionaries: GVariant's builders are variadic, which Swift can't call.
static inline GVariantBuilder *encore_dict_new(void) {
    return g_variant_builder_new(G_VARIANT_TYPE("a{sv}"));
}

static inline void encore_dict_add(GVariantBuilder *dict, const char *key, GVariant *value) {
    g_variant_builder_add(dict, "{sv}", key, value);
}

/// Ends the builder (and frees it) as an a{sv} value.
static inline GVariant *encore_dict_end(GVariantBuilder *dict) {
    GVariant *value = g_variant_builder_end(dict);
    g_variant_builder_unref(dict);
    return value;
}

/// org.freedesktop.DBus.Properties.PropertiesChanged for `changed` (an a{sv}).
static inline void encore_emit_properties_changed(GDBusConnection *connection, const char *path,
                                                  const char *interface, GVariant *changed) {
    g_dbus_connection_emit_signal(connection, NULL, path, "org.freedesktop.DBus.Properties",
                                  "PropertiesChanged",
                                  g_variant_new("(s@a{sv}as)", interface, changed, NULL), NULL);
}

/// A signal whose only argument is an int64 (MPRIS's Seeked).
static inline void encore_emit_int64(GDBusConnection *connection, const char *path, const char *interface,
                                     const char *signal, gint64 value) {
    g_dbus_connection_emit_signal(connection, NULL, path, interface, signal, g_variant_new("(x)", value), NULL);
}
