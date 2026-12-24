//
//  EncoreApp.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import WinAppSDK
import WinUI

/// Starts WinUI on a single-threaded apartment, which it needs: SwiftApplication.main's
/// multithreaded one lets screen readers call into the UI from other threads, and crash it.
@main
enum Main {
    static func main() {
        do {
            try withExtendedLifetime(WindowsAppRuntimeInitializer(threadingModel: .single)) {
                var app: EncoreApp?
                Application.start { _ in app = EncoreApp() }
                app?.onShutdown()
            }
        } catch {
            fatalError("Couldn't start the Windows App Runtime: \(error)")
        }
    }
}

/// The app, with Swift's main queue running inside WinUI's message loop.
final class EncoreApp: SwiftApplication {
    private var window: MainWindow?

    required init() { super.init() }

    override func onLaunched(_ args: LaunchActivatedEventArgs) {
        if let dispatcher = DispatcherQueue.getForCurrentThread() { MainQueue.attach(to: dispatcher) }
        MainActor.assumeIsolated { window = MainWindow() }
    }
}
