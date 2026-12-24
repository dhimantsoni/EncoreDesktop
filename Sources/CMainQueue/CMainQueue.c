//
//  CMainQueue.c
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

#include "CMainQueue.h"

#ifdef _WIN32
__declspec(dllimport) void *_dispatch_get_main_queue_handle_4CF(void);
__declspec(dllimport) void _dispatch_main_queue_callback_4CF(void *message);

void *encore_main_queue_event(void) { return _dispatch_get_main_queue_handle_4CF(); }
void encore_drain_main_queue(void) { _dispatch_main_queue_callback_4CF(0); }
#endif
