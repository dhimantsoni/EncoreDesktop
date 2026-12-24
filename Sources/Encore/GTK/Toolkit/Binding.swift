//
//  Binding.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import Dispatch
import Observation

private final class Alive { var value = true }

/// Keep `widget` showing the model: runs `update` now, and again whenever anything it read
/// from an `@Observable` model changes, until the widget is destroyed.
///
/// Only that widget updates: the playback clock ticking touches the time label, not the page.
@MainActor
func bind(_ widget: Obj, _ update: @escaping @MainActor () -> Void) {
    bind(widget, read: update, apply: {})
}

/// Like `bind(_:_:)`, but only what `read` reads is watched: `apply` builds widgets from its
/// result, and whatever those widgets read (each binding its own) doesn't redo this one.
@MainActor
func bind<Value>(_ widget: Obj, read: @escaping @MainActor () -> Value,
                 apply: @escaping @MainActor (Value) -> Void) {
    let alive = Alive()
    on(widget, "destroy") { alive.value = false }
    @MainActor func run() {
        guard alive.value else { return }
        let value = withObservationTracking(read) {
            // Fires before the change lands; update once it has.
            DispatchQueue.main.async { MainActor.assumeIsolated { run() } }
        }
        apply(value)
    }
    run()
}
