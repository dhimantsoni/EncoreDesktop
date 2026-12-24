//
//  WindowsProcessTests.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

#if os(Windows)
    import Foundation
    import Testing
    @testable import MPVPlayer

    struct WindowsProcessTests {
        @Test(arguments: [
            ("-J", "-J"),
            ("", "\"\""),
            (#"C:\Program Files\a.exe"#, #""C:\Program Files\a.exe""#),
            (#"say "hi""#, #""say \"hi\"""#),
            (#"ends in \"#, #""ends in \\""#),
            (#"C:\no\spaces\"#, #"C:\no\spaces\"#),
        ])
        func quotesArguments(argument: String, expected: String) {
            #expect(WindowsProcess.quoted(argument) == expected)
        }

        @Test func returnsOutputErrorsAndStatus() async throws {
            let cmd = "C:\\Windows\\System32\\cmd.exe"
            let (status, output, errors) = try await WindowsProcess.run(cmd, ["/c", "echo", "out&echo", "err>&2&exit", "3"])
            #expect(status == 3)
            #expect(String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "out")
            #expect(errors.trimmingCharacters(in: .whitespacesAndNewlines) == "err")
        }

        @Test func reportsAMissingProgram() async {
            await #expect(throws: WindowsProcess.Failure.self) { try await WindowsProcess.run("C:\\missing\\no.exe", []) }
        }
    }
#endif
