//
//  LifecycleManagerTests.swift
//  WindscribeTests
//
//  Created by Andre Fonseca on 02/11/2026.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Combine
import Foundation
import NetworkExtension
import Testing
import UIKit
@testable import Windscribe

@MainActor
@Suite("LifecycleManager foreground connectivity test")
struct LifecycleManagerTests {
    // MARK: - Properties

    private let logger = MockLogger()
    private let ipRepository = SuspendedTunnelTestIPRepository()
    private let vpnStateRepository = MockVPNStateRepository()
    private let sut: LifecycleManager

    // MARK: - Initializers

    init() {
        vpnStateRepository.mockStatus = .connected
        vpnStateRepository.configurationState = .initial
        vpnStateRepository.vpnInfo.send(Self.info(status: .connected))
        let preferences = MockPreferences()
        let locationsManager = MockLocationsManager()
        let configManager = ConfigurationsManager(
            logger: logger,
            keychainDb: LifecycleTestKeyChainDatabase(),
            fileDatabase: MockFileDatabase(),
            advanceRepository: MockAdvanceRepository(),
            wgRepository: LifecycleTestWireguardConfigRepository(),
            wgCredentials: MockWgCredentials(),
            preferences: preferences,
            locationsManager: locationsManager,
            ipRepository: ipRepository,
            userSessionRepository: MockUserSessionRepository(),
            locationListRepository: MockLocationListRepository(),
            bridgeAPI: MockWSNetBridgeAPI(),
            bridgeApiRepository: LifecycleTestBridgeApiRepository(),
            credentialsRepository: MockCredentialsRepository(),
            staticIpRepository: MockStaticIpRepository(),
            customConfigRepository: MockCustomConfigRepository(),
            antiCensorshipRepository: MockAntiCensorshipRepository()
        )
        sut = LifecycleManager(
            logger: logger,
            sessionManager: MockSessionManager(),
            preferences: preferences,
            vpnManager: MockVPNManager(),
            vpnStateRepository: vpnStateRepository,
            connectivity: MockConnectivityManager(),
            credentialsRepo: MockCredentialsRepository(),
            notificationRepo: MockNotificationRepository(),
            ipRepository: ipRepository,
            configManager: configManager,
            connectivityManager: MockProtocolManagerType(),
            locationsManager: locationsManager,
            antiCensorshipRepository: MockAntiCensorshipRepository(),
            wifiManager: MockWifiManager(),
            locationListRepository: MockLocationListRepository(),
            windowProvider: LifecycleTestWindowProvider(),
            checkUpdateRepository: LifecycleTestCheckUpdateRepository(),
            userSessionRepository: MockUserSessionRepository()
        )
    }

    // MARK: - Tests

    @Test("A test cancelled by backgrounding doesn't trigger a reconnect when it fails")
    func backgroundCancelsInFlightTest() async throws {
        sut.appEnteredForeground()
        let task = try #require(sut.testTask)
        await ipRepository.waitForTunnelTests(1)

        sut.appEnteredBackground()
        ipRepository.failPendingTest()
        _ = await task.result

        #expect(sut.testTask == nil)
        #expect(!logger.errorMessages.contains { $0.contains("Connected to VPN but no internet") })
    }

    @Test("A test that fails after the user disconnected doesn't reconnect")
    func disconnectDuringTestDoesNotReconnect() async throws {
        sut.appEnteredForeground()
        let task = try #require(sut.testTask)
        await ipRepository.waitForTunnelTests(1)

        vpnStateRepository.mockStatus = .disconnected
        ipRepository.failPendingTest()
        _ = await task.result

        #expect(sut.testTask == nil)
        #expect(!logger.errorMessages.contains { $0.contains("Connected to VPN but no internet") })
    }

    @Test("A test that fails while the user switches location doesn't reconnect")
    func switchDuringTestDoesNotReconnect() async throws {
        sut.appEnteredForeground()
        let task = try #require(sut.testTask)
        await ipRepository.waitForTunnelTests(1)

        vpnStateRepository.configurationState = .configuring
        ipRepository.failPendingTest()
        _ = await task.result

        #expect(sut.testTask == nil)
        #expect(!logger.errorMessages.contains { $0.contains("Connected to VPN but no internet") })
    }

    @Test("The next foreground starts a fresh test after a cancelled one")
    func foregroundAfterBackgroundStartsNewTest() async throws {
        sut.appEnteredForeground()
        let task = try #require(sut.testTask)
        await ipRepository.waitForTunnelTests(1)
        sut.appEnteredBackground()
        ipRepository.failPendingTest()
        _ = await task.result

        sut.appEnteredForeground()
        await ipRepository.waitForTunnelTests(2)

        #expect(ipRepository.tunnelTestCount == 2)
        sut.appEnteredBackground()
        ipRepository.failPendingTest()
    }

    @Test("A passed test refreshes the shown IP, since the exit IP may have changed while away")
    func passedTestRefreshesShownIP() async throws {
        sut.appEnteredForeground()
        let task = try #require(sut.testTask)
        await ipRepository.waitForTunnelTests(1)

        ipRepository.passPendingTest()
        _ = await task.result

        #expect(ipRepository.refreshCount == 1)
    }

    @Test("A failed test doesn't refresh the shown IP")
    func failedTestDoesNotRefresh() async throws {
        sut.appEnteredForeground()
        let task = try #require(sut.testTask)
        await ipRepository.waitForTunnelTests(1)

        vpnStateRepository.mockStatus = .disconnected
        ipRepository.failPendingTest()
        _ = await task.result

        #expect(ipRepository.refreshCount == 0)
    }

    @Test("A cold launch tests a connected tunnel once the VPN state loads")
    func coldLaunchTestsOnceStateLoads() async throws {
        vpnStateRepository.vpnInfo.send(nil)
        vpnStateRepository.mockStatus = .disconnected

        sut.appEnteredForeground()
        #expect(sut.testTask != nil)
        #expect(ipRepository.tunnelTestCount == 0)

        vpnStateRepository.mockStatus = .connected
        vpnStateRepository.vpnInfo.send(Self.info(status: .connected))
        await ipRepository.waitForTunnelTests(1)

        #expect(ipRepository.tunnelTestCount == 1)
        sut.appEnteredBackground()
        ipRepository.failPendingTest()
    }

    @Test("A cold launch doesn't test when the loaded VPN state is disconnected")
    func coldLaunchSkipsDisconnectedTunnel() async throws {
        vpnStateRepository.vpnInfo.send(nil)
        vpnStateRepository.mockStatus = .disconnected

        sut.appEnteredForeground()
        let task = try #require(sut.testTask)
        vpnStateRepository.vpnInfo.send(Self.info(status: .disconnected))
        _ = await task.result

        #expect(sut.testTask == nil)
        #expect(ipRepository.tunnelTestCount == 0)
    }

    @Test("Backgrounding while waiting for the VPN state cancels the cold launch test")
    func backgroundWhileWaitingForStateCancelsTest() async throws {
        vpnStateRepository.vpnInfo.send(nil)
        vpnStateRepository.mockStatus = .disconnected

        sut.appEnteredForeground()
        let task = try #require(sut.testTask)
        sut.appEnteredBackground()
        vpnStateRepository.mockStatus = .connected
        vpnStateRepository.vpnInfo.send(Self.info(status: .connected))
        _ = await task.result

        #expect(sut.testTask == nil)
        #expect(ipRepository.tunnelTestCount == 0)
    }

    // MARK: - Private

    private static func info(status: NEVPNStatus) -> VPNConnectionInfo {
        VPNConnectionInfo(
            selectedProtocol: VPNProtocolType.wireGuard.identifier,
            selectedPort: "443",
            status: status,
            server: nil,
            killSwitch: false,
            onDemand: false
        )
    }
}

// MARK: - Test doubles

// Holds every tunnel test open until the test fails it, like a test left running while the app is suspended.
@MainActor
private final class SuspendedTunnelTestIPRepository: IPRepository {
    let ipState = CurrentValueSubject<IPState?, Never>(nil)
    let currentIp = CurrentValueSubject<String?, Never>(nil)
    private(set) var tunnelTestCount = 0
    private(set) var refreshCount = 0
    private var pending: CheckedContinuation<Void, Error>?

    nonisolated func getIp() async throws {
        await MainActor.run { refreshCount += 1 }
    }

    nonisolated func getIp(useTunnelTest: Bool) async throws {
        try await suspendTunnelTest()
    }

    func waitForTunnelTests(_ count: Int) async {
        while tunnelTestCount < count || pending == nil {
            await Task.yield()
        }
    }

    func passPendingTest() {
        pending?.resume()
        pending = nil
    }

    func failPendingTest() {
        pending?.resume(throwing: WSNetTunnelTestRunner.Failure.timedOut)
        pending = nil
    }

    private func suspendTunnelTest() async throws {
        tunnelTestCount += 1
        try await withCheckedThrowingContinuation { pending = $0 }
    }
}

private final class LifecycleTestKeyChainDatabase: KeyChainDatabase {
    func save(username: String, password: String) {}
    func retrieve(username: String) -> Data? { nil }
    func isGhostAccountCreated() -> Bool { false }
    func setGhostAccountCreated() {}
}

private final class LifecycleTestWireguardConfigRepository: WireguardConfigRepository {
    func getCredentials(request _: WireguardConfigRequest) async throws {}
}

private final class LifecycleTestBridgeApiRepository: BridgeApiRepository {
    let bridgeIsAvailable = CurrentValueSubject<Bool, Never>(false)
    let isReady = false
}

private final class LifecycleTestWindowProvider: WindowProvider {
    var mainWindow: UIWindow? { nil }
    var shortcutType: ShortcutType = .none
    var sceneWindow: UIWindow?
    var pendingURL: URL?
    var pendingActivityType: String?
}

private final class LifecycleTestCheckUpdateRepository: CheckUpdateRepository {
    let updateAvailable = CurrentValueSubject<CheckUpdateModel?, Never>(nil)
    func checkForUpdate() {}
}
