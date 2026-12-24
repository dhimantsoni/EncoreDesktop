//
//  Binding.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import Dispatch
import Observation

/// How long bindings last: a page's end when it's closed, a rebuilt list's when it's rebuilt.
@MainActor
final class Scope {
    private(set) var isAlive = true
    private var children: [Scope] = []
    private var kept: [AnyObject] = []

    func child() -> Scope {
        let scope = Scope()
        scope.isAlive = isAlive
        children.removeAll { !$0.isAlive }
        children.append(scope)
        return scope
    }

    /// Hold on to a control its own event handler reads. WinUI keeps the control on screen but
    /// not its Swift object, and a handler capturing it strongly would never let go of it.
    func keep(_ control: AnyObject) { kept.append(control) }

    func end() {
        isAlive = false
        kept = []
        children.forEach { $0.end() }
        children = []
    }
}

/// Keep part of the UI showing the model: `apply` runs now with what `read` returns, and again
/// whenever anything `read` read changes, until `scope` ends.
///
/// Whatever `apply` builds binds in the scope it's given, which ends when it runs again.
@MainActor
func bind<Value>(_ scope: Scope, read: @escaping @MainActor () -> Value,
                 apply: @escaping @MainActor (Value, Scope) -> Void) {
    var inner: Scope?
    @MainActor func run() {
        guard scope.isAlive else { return }
        let value = withObservationTracking(read) {
            // Fires before the change lands; update once it has.
            DispatchQueue.main.async { MainActor.assumeIsolated { run() } }
        }
        inner?.end()
        let next = scope.child()
        inner = next
        apply(value, next)
    }
    run()
}
