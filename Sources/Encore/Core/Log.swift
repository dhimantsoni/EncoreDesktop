//
//  Log.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import Foundation

/// Writes a line to standard error, if there is one: a Windows app opened from Start has none.
func logLine(_ line: String) {
    try? FileHandle.standardError.write(contentsOf: Data("\(line)\n".utf8))
}
