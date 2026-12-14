//
//  BridgeCallTests.swift
//  WindscribeTests
//
//  Created by Claude Agent on 2026-12-03.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import Testing
@testable import Windscribe

@Suite("Waiting for a WSNet bridge call")
struct BridgeCallTests {
    private static let timeout: UInt64 = 500_000_000

    @Test("An answer that takes longer than WSNet's own per-request timeout still comes back")
    func slowAnswerReturns() async throws {
        let result = try await BridgeCall.wait(timeoutNanoseconds: Self.timeout) { completion in
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { completion(200, "ok") }
            return nil
        }
        #expect(result.0 == 200)
        #expect(result.1 == "ok")
    }

    @Test("A callback that never comes fails after the timeout")
    func missingAnswerTimesOut() async {
        await #expect(throws: (any Error).self) {
            try await BridgeCall.wait(timeoutNanoseconds: Self.timeout) { _ in nil }
        }
    }

    @Test("An answer after the timeout is ignored")
    func lateAnswerIsIgnored() async throws {
        var lateCompletion: ((Int32, String) -> Void)?
        await #expect(throws: (any Error).self) {
            try await BridgeCall.wait(timeoutNanoseconds: Self.timeout) { completion in
                lateCompletion = completion
                return nil
            }
        }
        lateCompletion?(200, "late")
    }

    @Test("The backstop outlasts WSNet's longest legitimate wait")
    func backstopIsLongEnough() {
        // Token fetch + request in flight + 2.1 s spacing + three 5 s sends 2.1 s apart.
        #expect(BridgeCall.timeoutNanoseconds >= 30_000_000_000)
    }
}
