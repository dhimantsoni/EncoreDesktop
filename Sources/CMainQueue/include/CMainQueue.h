//
//  CMainQueue.h
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

// libdispatch's hooks for a run loop it doesn't own, for the Windows UI (the GTK one has its
// own in CAdw). Empty on other platforms.

#pragma once

#ifdef _WIN32
/// The event libdispatch signals when work is queued for Swift's main actor.
void *encore_main_queue_event(void);
/// Runs the work queued for the main actor. Main thread only.
void encore_drain_main_queue(void);
#endif
