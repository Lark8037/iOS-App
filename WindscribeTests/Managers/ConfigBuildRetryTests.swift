//
//  ConfigBuildRetryTests.swift
//  WindscribeTests
//
//  Created by Andre Fonseca on 13/11/2026.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Combine
import Foundation
import Testing
@testable import Windscribe

@MainActor
@Suite("A config build that can't reach the API right after a tunnel stopped is retried once")
struct ConfigBuildRetryTests {
    // MARK: - Properties

    private static let settings = VPNUserSettings(killSwitch: false, allowLan: true, isRFC: true,
                                                  isCircumventCensorshipEnabled: false, onDemandRules: nil)

    private let wgRepository = ScriptedWireguardConfigRepository()
    private let sut: ConfigurationsManager

    // MARK: - Initializers

    init() {
        let preferences = MockPreferences()
        let locationsManager = MockLocationsManager()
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
            keychainDb: RetryTestKeyChainDatabase(),
            fileDatabase: MockFileDatabase(),
            advanceRepository: MockAdvanceRepository(),
            wgRepository: wgRepository,
            wgCredentials: MockWgCredentials(preferences: preferences),
            preferences: preferences,
            locationsManager: locationsManager,
            ipRepository: RetryTestIPRepository(),
            userSessionRepository: userSessionRepository,
            locationListRepository: locationListRepository,
            bridgeAPI: MockWSNetBridgeAPI(),
            bridgeApiRepository: RetryTestBridgeApiRepository(),
            credentialsRepository: MockCredentialsRepository(),
            staticIpRepository: MockStaticIpRepository(),
            customConfigRepository: MockCustomConfigRepository(),
            antiCensorshipRepository: MockAntiCensorshipRepository()
        )
    }

    // MARK: - Tests

    @Test("Unreachable right after a tunnel stopped: the build runs once more, then the connect fails",
          arguments: [Errors.unknownError, Errors.failOverFailed])
    func retriesOnceAfterRecentTunnelStop(error: Errors) async {
        sut.tunnelStoppedAt = Date()
        wgRepository.script = [.fail(error), .fail(error), .fail(error)]

        let failed = await connectFails()

        #expect(failed)
        #expect(wgRepository.requestCount == 2)
    }

    @Test("No tunnel stopped: no retry")
    func noRetryWithoutTunnelStop() async {
        wgRepository.script = [.fail(Errors.unknownError), .fail(Errors.unknownError)]

        let failed = await connectFails()

        #expect(failed)
        #expect(wgRepository.requestCount == 1)
    }

    @Test("Tunnel stopped longer ago than the window: no retry")
    func noRetryAfterOldTunnelStop() async {
        sut.tunnelStoppedAt = Date().addingTimeInterval(-(sut.tunnelStopRetryWindow + 1))
        wgRepository.script = [.fail(Errors.unknownError), .fail(Errors.unknownError)]

        let failed = await connectFails()

        #expect(failed)
        #expect(wgRepository.requestCount == 1)
    }

    @Test("Not a reachability failure: no retry")
    func noRetryForOtherErrors() async {
        sut.tunnelStoppedAt = Date()
        wgRepository.script = [.fail(Errors.wgLimitExceeded), .fail(Errors.wgLimitExceeded)]

        let failed = await connectFails()

        #expect(failed)
        #expect(wgRepository.requestCount == 1)
    }

    @Test("Cancelling the connect during the retry stops it")
    func cancelledConnectStopsRetry() async {
        sut.tunnelStoppedAt = Date()
        wgRepository.script = [.fail(Errors.unknownError), .suspend]

        let finished = ConnectFinishedFlag()
        let subscription = connect { _ in finished.set() }
        await wgRepository.waitForSuspendedRequest(unless: finished.isSet)
        subscription.cancel()
        wgRepository.finishRequest()
        let sawCancellation = await wgRepository.waitForCancellationResult()

        #expect(sawCancellation)
        #expect(wgRepository.requestCount == 2)
    }

    // MARK: - Private methods

    private func connect(completion: @escaping (Subscribers.Completion<Error>) -> Void = { _ in }) -> AnyCancellable {
        sut.connectAsync(locationID: "101", proto: VPNProtocolType.wireGuard.identifier,
                         port: "443", vpnSettings: Self.settings)
            .sink(receiveCompletion: completion, receiveValue: { _ in })
    }

    private func connectFails() async -> Bool {
        var subscription: AnyCancellable?
        let failed = await withCheckedContinuation { continuation in
            subscription = connect { completion in
                if case .failure = completion {
                    continuation.resume(returning: true)
                } else {
                    continuation.resume(returning: false)
                }
            }
        }
        subscription?.cancel()
        return failed
    }
}

// MARK: - Test doubles

// Answers each WireGuard registration with the next scripted step; a suspended one waits until the test finishes it.
@MainActor
private final class ScriptedWireguardConfigRepository: WireguardConfigRepository {
    enum Step {
        case fail(Error)
        case suspend
    }

    var script: [Step] = []
    private(set) var requestCount = 0
    private var pending: CheckedContinuation<Void, Never>?
    private var sawCancellation: Bool?

    nonisolated func getCredentials(request _: WireguardConfigRequest) async throws {
        try await runNextStep()
    }

    func waitForSuspendedRequest(unless finished: () -> Bool) async {
        while pending == nil && !finished() {
            await Task.yield()
        }
    }

    func finishRequest() {
        pending?.resume()
        pending = nil
    }

    func waitForCancellationResult() async -> Bool {
        while sawCancellation == nil && requestCount > 1 {
            await Task.yield()
        }
        return sawCancellation ?? false
    }

    private func runNextStep() async throws {
        requestCount += 1
        switch script.isEmpty ? .suspend : script.removeFirst() {
        case let .fail(error):
            throw error
        case .suspend:
            await withCheckedContinuation { pending = $0 }
            sawCancellation = Task.isCancelled
        }
    }
}

// Set from the connect's completion, which arrives off the main actor.
private final class ConnectFinishedFlag {
    private let lock = NSLock()
    private var finished = false

    func set() {
        lock.withLock { finished = true }
    }

    func isSet() -> Bool {
        lock.withLock { finished }
    }
}

private final class RetryTestKeyChainDatabase: KeyChainDatabase {
    func save(username: String, password: String) {}
    func retrieve(username: String) -> Data? { nil }
    func isGhostAccountCreated() -> Bool { false }
    func setGhostAccountCreated() {}
}

private final class RetryTestIPRepository: IPRepository {
    let ipState = CurrentValueSubject<IPState?, Never>(nil)
    let currentIp = CurrentValueSubject<String?, Never>(nil)

    func getIp() async throws {}
    func getIp(useTunnelTest: Bool) async throws {}
}

private final class RetryTestBridgeApiRepository: BridgeApiRepository {
    let bridgeIsAvailable = CurrentValueSubject<Bool, Never>(false)
    let isReady = false
}
