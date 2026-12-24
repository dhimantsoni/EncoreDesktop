//
//  MainQueue.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import CMainQueue
import Foundation
import WinAppSDK
import WinSDK

/// Runs work queued for Swift's main actor as soon as it's queued, inside WinUI's message loop.
/// This replaces swift-winui's MainRunLoopTickler, whose timer slows to once a second when idle.
enum MainQueue {
    private struct Shared: @unchecked Sendable {
        let event: HANDLE
        let dispatcher: DispatcherQueue
    }

    static func attach(to dispatcher: DispatcherQueue) {
        guard let event = encore_main_queue_event() else { return }
        let shared = Shared(event: event, dispatcher: dispatcher)
        let thread = Thread {
            let drained = DispatchSemaphore(value: 0)
            while true {
                WaitForSingleObject(shared.event, INFINITE)
                let queued = (try? shared.dispatcher.tryEnqueue {
                    // Before draining, so work queued meanwhile signals it again.
                    ResetEvent(shared.event)
                    encore_drain_main_queue()
                    drained.signal()
                }) ?? false
                // The window closed: the loop is gone.
                guard queued else { return }
                drained.wait()
            }
        }
        thread.name = "main queue"
        thread.start()
    }
}
