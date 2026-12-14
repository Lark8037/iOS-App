//
//  StandardOutputCaptureTests.swift
//  WindscribeTests
//
//  Created by Andre Fonseca on 2026-11-17.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import Testing
@testable import Windscribe

/// Uses stand-in descriptors: capturing the test process's real stdout would hide the test runner's own output.
@Suite("StandardOutputCapture", .serialized)
struct StandardOutputCaptureTests {
    // MARK: - Tests

    @Test("Lines written to the captured descriptors reach the log")
    func capturedLinesReachLog() async throws {
        let (logger, output, error) = try makeDescriptors()
        defer { close(output); close(error) }
        let capture = StandardOutputCapture(logger: logger, outputDescriptor: output, errorDescriptor: error)
        capture.start()

        write(output, "{\"lvl\":\"info\",\"mod\":\"wstunnel\",\"msg\":\"Listening on :65479\"}\n")
        write(error, "panic: runtime error: index out of range\n")

        #expect(await waitUntil {
            logger.infoMessages.contains("Listening on :65479")
                && logger.errorMessages.contains("panic: runtime error: index out of range")
        })
    }

    @Test("Before exit, an unfinished line is logged and the exit is noted")
    func drainBeforeExitLogsUnfinishedLine() throws {
        let (logger, output, error) = try makeDescriptors()
        defer { close(output); close(error) }
        let capture = StandardOutputCapture(logger: logger, outputDescriptor: output, errorDescriptor: error)
        capture.start()

        write(error, "fatal error: out of memory")
        capture.drainBeforeExit()

        #expect(logger.errorMessages.contains("fatal error: out of memory"))
        #expect(logger.errorMessages.last == "The process is exiting (exit() was called).")
    }

    @Test("Starting twice captures once")
    func startTwiceCapturesOnce() async throws {
        let (logger, output, error) = try makeDescriptors()
        defer { close(output); close(error) }
        let capture = StandardOutputCapture(logger: logger, outputDescriptor: output, errorDescriptor: error)
        capture.start()
        capture.start()

        write(output, "once\n")

        #expect(await waitUntil { logger.infoMessages.contains("once") })
        try await Task.sleep(for: .milliseconds(200))
        #expect(logger.infoMessages.filter { $0 == "once" }.count == 1)
    }

    // MARK: - Helpers

    private func makeDescriptors() throws -> (MockLogger, Int32, Int32) {
        let output = open("/dev/null", O_WRONLY)
        let error = open("/dev/null", O_WRONLY)
        try #require(output >= 0 && error >= 0)
        return (MockLogger(), output, error)
    }

    private func write(_ descriptor: Int32, _ text: String) {
        _ = text.utf8CString.withUnsafeBufferPointer { Darwin.write(descriptor, $0.baseAddress, $0.count - 1) }
    }

    private func waitUntil(timeout: Duration = .seconds(2), _ condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }
}
