//
//  ConnectAttemptIsolationTests.swift
//  WindscribeTests
//
//  Created by Andre Fonseca on 09/11/2026.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Combine
import Foundation
import Testing
@testable import Windscribe

@MainActor
@Suite("Connect attempts don't change state another attempt relies on")
struct ConnectAttemptIsolationTests {
    // MARK: - Properties

    private static let settings = VPNUserSettings(killSwitch: false, allowLan: true, isRFC: true,
                                                  isCircumventCensorshipEnabled: false, onDemandRules: nil)

    private let preferences = MockPreferences()
    private let locationsManager = MockLocationsManager()
    private let wgRepository = SuspendedWireguardConfigRepository()
    private let sut: ConfigurationsManager

    // MARK: - Initializers

    init() {
        let server = ServerMachineModel(id: 55, hostname: "ca-055.example", ip: "192.0.2.55", ip2: "198.51.100.155",
                                        ip3: "198.51.100.55", ipv6: 0, datacenterId: 101, weight: 100, netLoad: 10,
                                        sclass: 1, forceDisconnect: false)
        var datacenter = DatacenterModel(id: 101, city: "Toronto", nick: "The 6", iata: "YYZ", status: 1,
                                         gps: "43.6532,-79.3832", tz: "America/Toronto", p2p: 1, isPremium: 0,
                                         wgPubkey: "test-wg-key", wgEndpoint: "yyz-12-wg.example.com",
                                         ovpnX509: "test-x509", linkSpeed: 1000)
        datacenter.locationId = 1
        datacenter.servers = [server]
        let location = LocationModel(id: 1, name: "Canada", countryCode: "CA", shortName: "CA", sortOrder: 1,
                                     continent: "North America", datacenters: [datacenter])
        locationsManager.mockConnectionTargetType = .server
        locationsManager.mockLocation = (location, datacenter)
        preferences.mockPrivacyPopupAccepted = true

        let locationListRepository = MockLocationListRepository()
        locationListRepository.locationListSubject.send([location])
        locationListRepository.datacenterListSubject.send([datacenter])
        locationListRepository.serverListSubject.send([server])

        let userSessionRepository = MockUserSessionRepository()
        userSessionRepository.setMockSession(userId: "pro-user", isPremium: true)

        sut = ConfigurationsManager(
            logger: MockLogger(),
            keychainDb: AttemptTestKeyChainDatabase(),
            fileDatabase: MockFileDatabase(),
            advanceRepository: MockAdvanceRepository(),
            wgRepository: wgRepository,
            wgCredentials: MockWgCredentials(preferences: preferences),
            preferences: preferences,
            locationsManager: locationsManager,
            ipRepository: AttemptTestIPRepository(),
            userSessionRepository: userSessionRepository,
            locationListRepository: locationListRepository,
            bridgeAPI: MockWSNetBridgeAPI(),
            bridgeApiRepository: AttemptTestBridgeApiRepository(),
            credentialsRepository: MockCredentialsRepository(),
            staticIpRepository: MockStaticIpRepository(),
            customConfigRepository: MockCustomConfigRepository(),
            antiCensorshipRepository: MockAntiCensorshipRepository()
        )
    }

    // MARK: - Tests

    @Test("Cancelling a connect stops its WireGuard config build")
    func cancelledConnectStopsBuild() async throws {
        let subscription = sut.connectAsync(locationID: "101", proto: VPNProtocolType.wireGuard.identifier,
                                            port: "443", vpnSettings: Self.settings)
            .sink(receiveCompletion: { _ in }, receiveValue: { _ in })
        await wgRepository.waitForRequest()

        subscription.cancel()
        wgRepository.finishRequest()
        let sawCancellation = await wgRepository.waitForCancellationResult()

        #expect(sawCancellation)
    }

    @Test("A failed custom config doesn't exclude the previous location's node")
    func customConfigFailureKeepsPreviousNode() {
        preferences.mockLastNodeIP = "ph-006.example"
        locationsManager.mockConnectionTargetType = .custom

        sut.updateFailedNode(locationID: "custom_3")

        #expect(sut.failedServerHostnames.isEmpty)
    }

    @Test("A failed server location excludes its node")
    func serverFailureExcludesNode() {
        preferences.mockLastNodeIP = "ca-055.example"

        sut.updateFailedNode(locationID: "101")

        #expect(sut.failedServerHostnames == ["ca-055.example"])
    }
}

// MARK: - Test doubles

// Holds the WireGuard registration open until the test finishes it, then records whether the build was cancelled.
@MainActor
private final class SuspendedWireguardConfigRepository: WireguardConfigRepository {
    private var pending: CheckedContinuation<Void, Never>?
    private var sawCancellation: Bool?

    nonisolated func getCredentials(request _: WireguardConfigRequest) async throws {
        await suspendRequest()
    }

    func waitForRequest() async {
        while pending == nil {
            await Task.yield()
        }
    }

    func finishRequest() {
        pending?.resume()
        pending = nil
    }

    func waitForCancellationResult() async -> Bool {
        while sawCancellation == nil {
            await Task.yield()
        }
        return sawCancellation ?? false
    }

    private func suspendRequest() async {
        await withCheckedContinuation { pending = $0 }
        sawCancellation = Task.isCancelled
    }
}

private final class AttemptTestKeyChainDatabase: KeyChainDatabase {
    func save(username: String, password: String) {}
    func retrieve(username: String) -> Data? { nil }
    func isGhostAccountCreated() -> Bool { false }
    func setGhostAccountCreated() {}
}

private final class AttemptTestIPRepository: IPRepository {
    let ipState = CurrentValueSubject<IPState?, Never>(nil)
    let currentIp = CurrentValueSubject<String?, Never>(nil)

    func getIp() async throws {}
    func getIp(useTunnelTest: Bool) async throws {}
}

private final class AttemptTestBridgeApiRepository: BridgeApiRepository {
    let bridgeIsAvailable = CurrentValueSubject<Bool, Never>(false)
    let isReady = false
}
