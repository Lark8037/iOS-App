//
//  ConfigurationsManagerLogProtocolTests.swift
//  WindscribeTests
//
//  Created by Andre Fonseca on 2026-11-19.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Testing
@testable import Windscribe

@Suite("ConfigurationsManager log protocol")
struct ConfigurationsManagerLogProtocolTests {
    @Test("A custom config logs its own protocol, whatever is selected", arguments: [
        ("WireGuard", "UDP"),
        ("WireGuard", "TCP"),
        ("IKEv2", "WireGuard"),
        ("Stealth", "UDP")
    ])
    func customConfig_logsItsProtocol(requested: String, stored: String) {
        #expect(ConfigurationsManager.logProtocol(requested: requested, targetType: .custom, customConfigProtocol: stored) == stored)
    }

    @Test("Other locations log the requested protocol", arguments: [ConnectionTargetType.server, .staticIP])
    func otherTargets_logRequested(targetType: ConnectionTargetType) {
        #expect(ConfigurationsManager.logProtocol(requested: "IKEv2", targetType: targetType, customConfigProtocol: "UDP") == "IKEv2")
    }

    @Test("Without a target type or a stored custom config, the requested protocol is logged")
    func unknownTargetOrMissingConfig_logRequested() {
        #expect(ConfigurationsManager.logProtocol(requested: "WireGuard", targetType: nil, customConfigProtocol: nil) == "WireGuard")
        #expect(ConfigurationsManager.logProtocol(requested: "WireGuard", targetType: .custom, customConfigProtocol: nil) == "WireGuard")
        #expect(ConfigurationsManager.logProtocol(requested: "WireGuard", targetType: .custom, customConfigProtocol: "") == "WireGuard")
    }
}
