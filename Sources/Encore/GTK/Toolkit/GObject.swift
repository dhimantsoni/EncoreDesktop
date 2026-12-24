//
//  GObject.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/24/26.
//

import CAdw

/// A GTK object (a widget, texture, list model…), as GTK's C API hands them out.
typealias Obj = UnsafeMutableRawPointer

// GTK's C functions take typed pointers for some classes and opaque ones for others;
// `c(_:)` turns an `Obj` into whichever the call takes, and `obj(_:)` turns results back.

@inline(__always) func c<T>(_ o: Obj) -> UnsafeMutablePointer<T> { o.assumingMemoryBound(to: T.self) }
@inline(__always) func c(_ o: Obj) -> OpaquePointer { OpaquePointer(o) }
@inline(__always) func obj<T>(_ p: UnsafeMutablePointer<T>?) -> Obj { Obj(p!) }
@inline(__always) func obj(_ p: OpaquePointer?) -> Obj { Obj(p!) }

@inline(__always) func gbool(_ b: Bool) -> gboolean { b ? 1 : 0 }

// MARK: Signals

/// Swift closures kept alive by GTK for as long as the signal is connected.
private final class Box<F> {
    let f: F
    init(_ f: F) { self.f = f }
}

private let releaseBox: GClosureNotify = { data, _ in
    guard let data else { return }
    Unmanaged<AnyObject>.fromOpaque(data).release()
}

private func retain<F>(_ f: F) -> Obj { Unmanaged.passRetained(Box(f)).toOpaque() }
private func unbox<F>(_ data: Obj?, _: F.Type) -> F { Unmanaged<Box<F>>.fromOpaque(data!).takeUnretainedValue().f }

/// Run `f` when `object` emits `signal` (one with no arguments of its own).
@discardableResult
func on(_ object: Obj, _ signal: String, _ f: @escaping @MainActor () -> Void) -> gulong {
    typealias F = @MainActor () -> Void
    return encore_connect(object, signal, { _, data in
        let f = unbox(data, F.self)
        MainActor.assumeIsolated { f() }
    }, retain(f as F), releaseBox)
}

/// A signal with one pointer argument (a list row, a page…).
@discardableResult
func on(_ object: Obj, _ signal: String, _ f: @escaping @MainActor (Obj?) -> Void) -> gulong {
    typealias F = @MainActor (Obj?) -> Void
    return encore_connect_pointer(object, signal, { _, arg, data in
        let f = unbox(data, F.self)
        MainActor.assumeIsolated { f(arg) }
    }, retain(f as F), releaseBox)
}

/// A signal with one integer argument (a position, an index…).
@discardableResult
func on(_ object: Obj, _ signal: String, _ f: @escaping @MainActor (Int32) -> Void) -> gulong {
    typealias F = @MainActor (Int32) -> Void
    return encore_connect_int(object, signal, { _, arg, data in
        let f = unbox(data, F.self)
        MainActor.assumeIsolated { f(arg) }
    }, retain(f as F), releaseBox)
}

/// A slider moved by the user (not by code): GtkRange's change-value.
func onUserChange(_ range: Obj, _ f: @escaping @MainActor (Double) -> Void) {
    typealias F = @MainActor (Double) -> Void
    encore_connect_range(range, "change-value", { _, _, value, data in
        let f = unbox(data, F.self)
        MainActor.assumeIsolated { f(value) }
        return 0
    }, retain(f as F), releaseBox)
}
