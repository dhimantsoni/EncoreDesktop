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
