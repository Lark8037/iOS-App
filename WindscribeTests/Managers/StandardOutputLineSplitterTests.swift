//
//  StandardOutputLineSplitterTests.swift
//  WindscribeTests
//
//  Created by Andre Fonseca on 2026-11-17.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import Testing
@testable import Windscribe

@Suite("StandardOutputLineSplitter")
struct StandardOutputLineSplitterTests {
    // MARK: - Tests

    @Test("Each complete line becomes one record; empty lines are skipped")
    func completeLines() {
        var splitter = StandardOutputLineSplitter(module: "stdout", level: .info)

        let lines = splitter.append(Data("first\n\n  \nsecond\n".utf8))

        #expect(lines == [
            .init(level: .info, module: "stdout", message: "first"),
            .init(level: .info, module: "stdout", message: "second")
        ])
    }

    @Test("A line split across reads is logged once it's complete")
    func partialLine() {
        var splitter = StandardOutputLineSplitter(module: "stderr", level: .error)

        #expect(splitter.append(Data("panic: runtime err".utf8)).isEmpty)
        let lines = splitter.append(Data("or: invalid memory address\ngoroutine 7".utf8))

        #expect(lines == [.init(level: .error, module: "stderr", message: "panic: runtime error: invalid memory address")])
        #expect(splitter.finish() == .init(level: .error, module: "stderr", message: "goroutine 7"))
        #expect(splitter.finish() == nil)
    }

    @Test("zap JSON lines keep their module, level and message", arguments: [
        ("{\"lvl\":\"info\",\"tm\":\"2026-11-17 10:00:00.000\",\"mod\":\"wstunnel\",\"msg\":\"Listening on :65479\"}",
         StandardOutputLineSplitter.Line(level: .info, module: "wstunnel", message: "Listening on :65479")),
        ("{\"lvl\":\"error\",\"mod\":\"wstunnel\",\"msg\":\"Error on handshake: EOF\"}",
         .init(level: .error, module: "wstunnel", message: "Error on handshake: EOF")),
        ("{\"lvl\":\"warn\",\"msg\":\"no module\"}",
         .init(level: .error, module: "stdout", message: "no module"))
    ])
    func zapLines(json: String, expected: StandardOutputLineSplitter.Line) {
        var splitter = StandardOutputLineSplitter(module: "stdout", level: .info)

        #expect(splitter.append(Data((json + "\n").utf8)) == [expected])
    }

    @Test("Text that only looks like JSON is logged as it is")
    func nonZapJSON() {
        var splitter = StandardOutputLineSplitter(module: "stdout", level: .info)

        #expect(splitter.append(Data("{not json\n{\"other\":1}\n".utf8)) == [
            .init(level: .info, module: "stdout", message: "{not json"),
            .init(level: .info, module: "stdout", message: "{\"other\":1}")
        ])
    }
}
