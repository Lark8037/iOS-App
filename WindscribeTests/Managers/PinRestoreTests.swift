//
//  PinRestoreTests.swift
//  WindscribeTests
//
//  Created by Claude Agent on 2026-12-03.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Testing
@testable import Windscribe

@Suite("Restoring a pin the node dropped")
struct PinRestoreTests {
    @Test("Re-pins only when a pinned IPv4 exit drifted, with the bridge ready, outside custom configs", arguments: [
        // exit IP, pinned IP, custom config, bridge ready, expected
        ("155.254.22.57", "155.254.22.56", false, true, "155.254.22.56"),
        ("155.254.22.56", "155.254.22.56", false, true, nil),
        ("155.254.22.57", nil, false, true, nil),
        (nil, "155.254.22.56", false, true, nil),
        ("2001:db8::1", "155.254.22.56", false, true, nil),
        ("155.254.22.57", "155.254.22.56", true, true, nil),
        ("155.254.22.57", "155.254.22.56", false, false, nil)
    ] as [(String?, String?, Bool, Bool, String?)])
    func lostPin(exitIp: String?, pinnedIp: String?, isCustomConfig: Bool, isBridgeReady: Bool, expected: String?) {
        #expect(ConfigurationsManager.lostPin(exitIp: exitIp, pinnedIp: pinnedIp,
                                              isCustomConfig: isCustomConfig, isBridgeReady: isBridgeReady) == expected)
    }
}
