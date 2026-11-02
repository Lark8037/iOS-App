//
//  ProtocolManagerFailoverCountdownTests.swift
//  WindscribeTests
//
//  Created by Andre Fonseca on 2026-11-02.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import XCTest
import Combine
@testable import Windscribe

final class ProtocolManagerFailoverCountdownTests: XCTestCase {
    // MARK: - Properties

    private var protocolManager: ProtocolManager!
    private var cancellables: Set<AnyCancellable>!

    // MARK: - Lifecycle

    override func setUp() {
        super.setUp()
        let logger = MockLogger()
        let preferences = MockPreferences()
        preferences.mockConnectionMode.send(Fields.Values.auto)
        let connectivity = MockConnectivityManager()
        connectivity.mockInternetAvailable = true
        protocolManager = ProtocolManager(
            logger: logger,
            connectivity: connectivity,
            preferences: preferences,
            securedNetwork: WifiNetworkRepositoryImpl(
                preferences: preferences,
                localDatabase: MockLocalDatabase(),
                connectivity: connectivity,
                logger: logger
            ),
            customConfigRepository: MockCustomConfigRepository(),
            locationManager: MockLocationsManager(),
            portMapRepository: MockPortMapRepository(),
            vpnStateRepository: MockVPNStateRepository(),
            wifiManager: MockWifiManager()
        )
        cancellables = Set<AnyCancellable>()
    }

    override func tearDown() {
        protocolManager = nil
        cancellables = nil
        super.tearDown()
    }

    // MARK: - Tests

    func testStopFailoverCountdownStopsRunningCountdown() async throws {
        await startCountdown()

        let countdownStopped = expectation(description: "countdown stopped")
        protocolManager.failOverTimerCompletedSubject
            .sink { countdownStopped.fulfill() }
            .store(in: &cancellables)
        var didTick = false
        protocolManager.displayProtocolsSubject
            .sink { protocols in
                if protocols.contains(where: { $0.viewType == .nextUp(countdown: 9) }) {
                    didTick = true
                }
            }
            .store(in: &cancellables)

        protocolManager.stopFailoverCountdown()
        await fulfillment(of: [countdownStopped], timeout: 2)

        // The first tick would fire one second after the countdown started.
        try await Task.sleep(nanoseconds: 1_500_000_000)
        XCTAssertFalse(didTick)
    }

    func testStopFailoverCountdownWithoutCountdownLeavesProtocolsUnchanged() async {
        await protocolManager.refreshProtocols(shouldReset: true, shouldReconnect: false)
        let protocolsBefore = protocolManager.protocolsToConnectList.map(\.viewType)

        let countdownStopped = expectation(description: "countdown stopped")
        countdownStopped.isInverted = true
        protocolManager.failOverTimerCompletedSubject
            .sink { countdownStopped.fulfill() }
            .store(in: &cancellables)

        protocolManager.stopFailoverCountdown()
        await fulfillment(of: [countdownStopped], timeout: 0.5)

        XCTAssertEqual(protocolManager.protocolsToConnectList.map(\.viewType), protocolsBefore)
    }

    // MARK: - Private Methods

    private func startCountdown() async {
        await protocolManager.refreshProtocols(shouldReset: true, shouldReconnect: false)
        let countdownStarted = expectation(description: "countdown started")
        protocolManager.showProtocolSwitchTrigger
            .sink { countdownStarted.fulfill() }
            .store(in: &cancellables)

        await protocolManager.onProtocolFail()
        await fulfillment(of: [countdownStarted], timeout: 2)
    }
}
