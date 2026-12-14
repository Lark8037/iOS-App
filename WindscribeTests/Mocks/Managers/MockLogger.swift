//
//  MockLogger.swift
//  WindscribeTests
//
//  Created by Soner Yuksel on 2025-02-12.
//  Copyright © 2025 Windscribe. All rights reserved.
//

import Foundation

@testable import Windscribe

class MockLogger: FileLogger {
    var logDirectory: URL?

    // Call tracking properties
    var logDCalled: Bool { lock.withLock { _logDCalled } }
    var logICalled: Bool { lock.withLock { _logICalled } }
    var logECalled: Bool { lock.withLock { _logECalled } }
    var logWSNetCalled: Bool { lock.withLock { _logWSNetCalled } }
    var lastLogDTag: String?
    var lastLogDMessage: String?
    var lastLogITag: String?
    var lastLogIMessage: String?
    var lastLogETag: String?
    var lastLogEMessage: String?
    private(set) var infoMessages: [String] = []
    private(set) var errorMessages: [String] = []

    // Guards the tracking state so the mock is safe under concurrent logging.
    private let lock = NSLock()
    private var _logDCalled = false
    private var _logICalled = false
    private var _logECalled = false
    private var _logWSNetCalled = false

    func getLogData() async throws -> String {
        return "Test Logs"
    }

    func getLogData(for _: LogExportPurpose) async throws -> String {
        return "Test Logs"
    }

    func clearLogs() async throws {}

    func logDeviceInfo() {}

    func logD(_ tag: String, _ message: String) {
        recordD(tag, message)
    }

    func logD(_ tag: String, _ message: String, flushImmediately: Bool) {
        recordD(tag, message)
    }

    func logI(_ tag: String, _ message: String) {
        recordI(tag, message)
    }

    func logI(_ tag: String, _ message: String, flushImmediately: Bool) {
        recordI(tag, message)
    }

    func logE(_ tag: String, _ message: String) {
        recordE(tag, message)
    }

    func logE(_ tag: String, _ message: String, flushImmediately: Bool) {
        recordE(tag, message)
    }

    func logWSNet(_ message: String) {
        lock.withLock { _logWSNetCalled = true }
        print("[MOCK LOGGER WSNET] \(message)")
    }

    func logI(_ tag: Any, _ message: String) {
        recordI(String(describing: tag), message)
    }

    func logE(_ tag: Any, _ message: String) {
        recordE(String(describing: tag), message)
    }

    func logD(_ object: Any, _ message: String) {
        recordD(String(describing: object), message)
    }

    private func recordD(_ tag: String, _ message: String) {
        lock.withLock {
            _logDCalled = true
            lastLogDTag = tag
            lastLogDMessage = message
        }
        print("[MOCK LOGGER DEBUG] \(tag): \(message)")
    }

    private func recordI(_ tag: String, _ message: String) {
        lock.withLock {
            _logICalled = true
            lastLogITag = tag
            lastLogIMessage = message
            infoMessages.append(message)
        }
        print("[MOCK LOGGER INFO] \(tag): \(message)")
    }

    private func recordE(_ tag: String, _ message: String) {
        lock.withLock {
            _logECalled = true
            lastLogETag = tag
            lastLogEMessage = message
            errorMessages.append(message)
        }
        print("[MOCK LOGGER ERROR] \(tag): \(message)")
    }

    // Test helper method
    func reset() {
        lock.withLock {
            _logDCalled = false
            _logICalled = false
            _logECalled = false
            _logWSNetCalled = false
            lastLogDTag = nil
            lastLogDMessage = nil
            lastLogITag = nil
            lastLogIMessage = nil
            lastLogETag = nil
            lastLogEMessage = nil
            infoMessages.removeAll()
            errorMessages.removeAll()
        }
    }
}
