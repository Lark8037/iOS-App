//
//  StandardOutputLineSplitter.swift
//  Windscribe
//
//  Created by Andre Fonseca on 2026-11-17.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation

/// Turns the bytes read from stdout or stderr into log records, one per line. Lines from the WStunnel proxy
/// arrive as zap JSON (`{"lvl":…,"mod":…,"msg":…}`) and keep their module, level and message; any other line is
/// logged as it is.
struct StandardOutputLineSplitter {
    // MARK: - Types

    struct Line: Equatable {
        let level: LogLevel
        let module: String
        let message: String
    }

    // MARK: - Properties

    /// The module for lines that don't name their own.
    let module: String
    /// The level for lines that don't name their own.
    let level: LogLevel

    private var partialLine = Data()

    // MARK: - Initialization

    init(module: String, level: LogLevel) {
        self.module = module
        self.level = level
    }

    // MARK: - Methods

    /// The complete lines in `data`. An unfinished last line waits for the next call or `finish()`.
    mutating func append(_ data: Data) -> [Line] {
        partialLine.append(data)
        var lines: [Line] = []
        while let newline = partialLine.firstIndex(of: UInt8(ascii: "\n")) {
            let lineData = partialLine[partialLine.startIndex..<newline]
            partialLine.removeSubrange(partialLine.startIndex...newline)
            if let line = line(from: lineData) {
                lines.append(line)
            }
        }
        return lines
    }

    /// The unfinished last line, once the stream has ended.
    mutating func finish() -> Line? {
        defer { partialLine.removeAll() }
        return line(from: partialLine)
    }

    // MARK: - Private Methods

    private func line(from data: Data) -> Line? {
        guard let decoded = String(bytes: data, encoding: .utf8) else {
            return Line(level: level, module: module, message: "\(data.count) bytes that aren't UTF-8")
        }
        let text = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        guard text.hasPrefix("{"),
              let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
              let message = object["msg"] as? String else {
            return Line(level: level, module: module, message: text)
        }
        let lineModule = (object["mod"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? module
        return Line(level: Self.level(zapLevel: object["lvl"] as? String) ?? level, module: lineModule, message: message)
    }

    private static func level(zapLevel: String?) -> LogLevel? {
        switch zapLevel {
        case "debug": .debug
        case "info": .info
        case "warn", "error", "dpanic", "panic", "fatal": .error
        default: nil
        }
    }
}
