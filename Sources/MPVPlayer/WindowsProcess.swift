//
//  WindowsProcess.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

#if os(Windows)
    import Foundation
    import WinSDK

    /// Starts command-line tools without a console window, which Foundation's `Process` can't:
    /// a windowed app has no console to share, so Windows would open one for each.
    enum WindowsProcess {
        struct Failure: Error, CustomStringConvertible {
            let description: String
            init(_ what: String) { description = "\(what) (Windows error \(GetLastError()))" }
        }

        /// A handle that can go to another thread.
        private struct Handle: @unchecked Sendable { let raw: HANDLE }

        /// Closing it ends whatever still runs in it, so the tools don't outlive Encore. Windows
        /// closes it when Encore exits, however that happens.
        private static let job: Handle? = {
            guard let job = CreateJobObjectW(nil, nil) else { return nil }
            var limits = JOBOBJECT_EXTENDED_LIMIT_INFORMATION()
            limits.BasicLimitInformation.LimitFlags = DWORD(JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE)
            SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits,
                                    DWORD(MemoryLayout.size(ofValue: limits)))
            return Handle(raw: job)
        }()

        /// Runs `path` with `args` and returns its exit status, standard output and standard error.
        static func run(_ path: String, _ args: [String]) async throws -> (Int32, Data, String) {
            let (process, out, err) = try start(path, args)
            defer { CloseHandle(process.raw) }
            // Drain both pipes at once so a chatty stderr can't block the process.
            async let output = Task.detached { readToEnd(out) }.value
            async let errors = Task.detached { readToEnd(err) }.value
            let (data, errorData) = await (output, errors)
            let status = await Task.detached {
                WaitForSingleObject(process.raw, INFINITE)
                var status: DWORD = 0
                GetExitCodeProcess(process.raw, &status)
                return Int32(bitPattern: status)
            }.value
            return (status, data, String(decoding: errorData, as: UTF8.self))
        }

        private static func start(_ path: String, _ args: [String]) throws -> (Handle, out: Handle, err: Handle) {
            let (outRead, outWrite) = try pipe()
            defer { CloseHandle(outWrite.raw) }
            let (errRead, errWrite) = try pipe()
            defer { CloseHandle(errWrite.raw) }
            var started = false
            defer { if !started { CloseHandle(outRead.raw); CloseHandle(errRead.raw) } }

            // Hand over just these two. Otherwise tools running at once would hold each other's
            // pipes open, and reading one's output would wait for the other to finish.
            var inherited: [HANDLE?] = [outWrite.raw, errWrite.raw]
            var size: SIZE_T = 0
            InitializeProcThreadAttributeList(nil, 1, 0, &size)
            let attributes = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: 16)
            defer { attributes.deallocate() }
            let list = OpaquePointer(attributes)
            guard InitializeProcThreadAttributeList(list, 1, 0, &size) else { throw Failure("Couldn't prepare \(path)") }
            defer { DeleteProcThreadAttributeList(list) }

            let handleList: DWORD_PTR = 0x0002_0002  // PROC_THREAD_ATTRIBUTE_HANDLE_LIST
            var info = PROCESS_INFORMATION()
            let created = inherited.withUnsafeMutableBytes { handles -> Bool in
                guard UpdateProcThreadAttribute(list, 0, handleList, handles.baseAddress, SIZE_T(handles.count), nil, nil)
                else { return false }
                var startup = STARTUPINFOEXW()
                startup.StartupInfo.cb = DWORD(MemoryLayout<STARTUPINFOEXW>.size)
                startup.StartupInfo.dwFlags = DWORD(STARTF_USESTDHANDLES)
                startup.StartupInfo.hStdOutput = outWrite.raw
                startup.StartupInfo.hStdError = errWrite.raw
                startup.lpAttributeList = list
                var command = Array(([path] + args).map(quoted).joined(separator: " ").utf16) + [0]
                let flags = DWORD(CREATE_NO_WINDOW) | DWORD(EXTENDED_STARTUPINFO_PRESENT) | DWORD(CREATE_SUSPENDED)
                return withUnsafeMutablePointer(to: &startup) {
                    $0.withMemoryRebound(to: STARTUPINFOW.self, capacity: 1) {
                        CreateProcessW(nil, &command, nil, nil, true, flags, nil, nil, $0, &info)
                    }
                }
            }
            guard created, let process = info.hProcess, let thread = info.hThread else {
                throw Failure("Couldn't start \(path)")
            }
            // In the job before it runs, so what it starts (yt-dlp starts deno) is in it too.
            if let job { AssignProcessToJobObject(job.raw, process) }
            ResumeThread(thread)
            CloseHandle(thread)
            started = true
            return (Handle(raw: process), outRead, errRead)
        }

        /// A pipe whose writing end can be handed to another process.
        private static func pipe() throws -> (read: Handle, write: Handle) {
            var read: HANDLE?, write: HANDLE?
            guard CreatePipe(&read, &write, nil, 0), let read, let write else { throw Failure("Couldn't open a pipe") }
            SetHandleInformation(write, DWORD(HANDLE_FLAG_INHERIT), DWORD(HANDLE_FLAG_INHERIT))
            return (Handle(raw: read), Handle(raw: write))
        }

        private static func readToEnd(_ handle: Handle) -> Data {
            defer { CloseHandle(handle.raw) }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 65536)
            var count: DWORD = 0
            while ReadFile(handle.raw, &buffer, DWORD(buffer.count), &count, nil), count > 0 {
                data.append(contentsOf: buffer[..<Int(count)])
            }
            return data
        }

        /// `argument` as programs parse it back out of a command line: in quotes, with quotes
        /// escaped and any backslashes before a quote doubled.
        static func quoted(_ argument: String) -> String {
            if !argument.isEmpty, !argument.contains(where: { " \t\n\"".contains($0) }) { return argument }
            var out = "\"", backslashes = 0
            for character in argument {
                if character == "\\" { backslashes += 1; continue }
                let count = character == "\"" ? backslashes * 2 + 1 : backslashes
                out += String(repeating: "\\", count: count) + String(character)
                backslashes = 0
            }
            return out + String(repeating: "\\", count: backslashes * 2) + "\""
        }
    }
#endif
