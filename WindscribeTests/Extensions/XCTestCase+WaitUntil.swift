//
//  XCTestCase+WaitUntil.swift
//  WindscribeTests
//
//  Created by Andre Fonseca on 2026-10-29.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import XCTest

extension XCTestCase {
    /// Polls `condition` every 10 ms until it holds or `timeout` passes, then asserts it.
    /// Use it instead of a fixed sleep: it returns as soon as the async work lands and
    /// still passes on a slow runner.
    func waitUntil(timeout: TimeInterval = 5.0,
                   file: StaticString = #filePath,
                   line: UInt = #line,
                   condition: @escaping () async -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while await !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        let isMet = await condition()
        XCTAssertTrue(isMet, "Condition was not met within \(timeout)s", file: file, line: line)
    }
}
