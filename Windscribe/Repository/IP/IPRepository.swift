//
//  IPRepositoryImpl.swift
//  Windscribe
//
//  Created by Ginder Singh on 2023-12-24.
//  Copyright © 2023 Windscribe. All rights reserved.
//

import Foundation
import NetworkExtension
import Swinject
import Combine

enum IPState: Equatable {
    case available(String), updating, unavailable
}

enum IPRepositoryError: Error, Equatable {
    /// The tunnel test saw the IP from before connecting, so traffic isn't going through the tunnel.
    case tunnelNotUsed
}

protocol IPRepository {
    var ipState: CurrentValueSubject<IPState?, Never> { get }
    var currentIp: CurrentValueSubject<String?, Never> { get }
    func getIp(useTunnelTest: Bool) async throws
    func getIp() async throws
}

class IPRepositoryImpl: IPRepository {
    private let apiManager: APIManager
    private let localDatabase: LocalDatabase  // Kept for migration from older versions
    private let preferences: Preferences
    private let vpnStateRepository: VPNStateRepository
    private let logger: FileLogger
    private var wasObserved = false
    // The last /myip result fetched while none of our tunnels was up.
    private var untunnelledIp: String?
    private var cancellables = Set<AnyCancellable>()

    var ipState: CurrentValueSubject<IPState?, Never>
    let currentIp: CurrentValueSubject<String?, Never>

    init(apiManager: APIManager,
         localDatabase: LocalDatabase,
         preferences: Preferences,
         vpnStateRepository: VPNStateRepository,
         logger: FileLogger) {
        self.apiManager = apiManager
        self.localDatabase = localDatabase
        self.preferences = preferences
        self.vpnStateRepository = vpnStateRepository
        self.logger = logger

        // Migration: Check if IP exists in Realm (from older app versions)
        // If yes, migrate it to Preferences for future use
        if let realmIp = localDatabase.getIp() {
            logger.logI("IPRepositoryImpl", "Migrating IP from Realm to Preferences: \(realmIp.userIp.redactedIP)")
            preferences.saveCurrentIpAddress(ip: realmIp.userIp)
        }

        // Load cached IP from Preferences and initialize BehaviorSubject with correct initial state
        // This ensures subscribers immediately get the correct value without race conditions
        let initialState: IPState?
        if let cachedIp = preferences.getCurrentIpAddress() {
            logger.logI("IPRepositoryImpl", "Loaded cached IP from Preferences: \(cachedIp.redactedIP)")
            initialState = .available(cachedIp)
            self.currentIp = CurrentValueSubject<String?, Never>(cachedIp)
            wasObserved = true
        } else {
            logger.logI("IPRepositoryImpl", "No cached IP found in Preferences")
            initialState = .unavailable
            self.currentIp = CurrentValueSubject<String?, Never>(nil)
        }

        self.ipState = CurrentValueSubject<IPState?, Never>(initialState)

        // Set up async observation for Preferences changes
        load()
    }

    /// Observes Preferences changes for IP updates
    private func load() {
        preferences.getCurrentIpAddressObservable()
            .dropFirst() // Skip initial emission since we already set initial state in init()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] ipAddress in
                guard let self = self else { return }
                self.wasObserved = true
                if let ipAddress = ipAddress {
                    self.updateState(.available(ipAddress))
                    self.currentIp.send(ipAddress)
                } else {
                    self.updateState(.unavailable)
                }
            }
            .store(in: &cancellables)
    }

    func getIp() async throws {
        try await getIp(useTunnelTest: false)
    }

    /// Fetches the current IP from the API and updates Preferences
    /// - Parameter useTunnelTest: If true, runs the WSNet tunnel test for connectivity validation. If false (default), uses /myip endpoint.
    func getIp(useTunnelTest: Bool) async throws {
        let lastState = ipState.value

        // Only show .updating if we don't have a valid IP already
        // This keeps the cached IP visible while fetching fresh data
        if case .available(_)? = lastState {
            // Keep showing cached IP while updating in background
            logger.logI("IPRepositoryImpl", "Fetching fresh IP while keeping cached IP visible (useTunnelTest: \(useTunnelTest))")
        } else {
            updateState(.updating)
        }

        do {
            let wasTunnelDown = isTunnelDown()
            let ipAddress = try await apiManager.getIp(useTunnelTest: useTunnelTest)
            guard !useTunnelTest else {
                // if it was just for testing conectivity do not update the ip
                logger.logI("IPRepositoryImpl", "IP connectivity found with: \(ipAddress.redactedIP)")
                if await isUntunnelledIp(ipAddress) {
                    logger.logE("IPRepositoryImpl", "Tunnel test saw the IP from before connecting: \(ipAddress.redactedIP)")
                    throw IPRepositoryError.tunnelNotUsed
                }
                restoreState(lastState)
                return
            }
            if !wasObserved {
                await MainActor.run {
                    load()
                    updateState(.available(ipAddress))
                }
            }
            logger.logI("IPRepositoryImpl", "IP was refreshed with: \(ipAddress.redactedIP)")
            if wasTunnelDown && isTunnelDown() {
                await MainActor.run {
                    untunnelledIp = ipAddress
                }
            }
            currentIp.send(ipAddress)
            preferences.saveCurrentIpAddress(ip: ipAddress)
        } catch {
            restoreState(lastState)
            throw error
        }
    }

    // Known disconnected (or no profile) and not configuring. An unknown status doesn't count, because
    // the app can launch with a tunnel already running.
    private func isTunnelDown() -> Bool {
        guard vpnStateRepository.configurationState == .initial,
              let status = vpnStateRepository.vpnInfo.value?.status else {
            return false
        }
        return status == .disconnected || status == .invalid
    }

    // A custom config can legitimately exit from the user's own network.
    @MainActor
    private func isUntunnelledIp(_ ipAddress: String) -> Bool {
        untunnelledIp == ipAddress && !preferences.isCustomConfigSelected()
    }

    private func updateState(_ ipState: IPState?) {
        DispatchQueue.main.async {
            self.ipState.send(ipState)
        }
    }

    // Undoes the `.updating` a fetch showed. An IP published by another fetch in the meantime (a `/myip` that
    // finished first) is newer than `lastState`, so it stays.
    private func restoreState(_ lastState: IPState?) {
        DispatchQueue.main.async {
            guard self.ipState.value == .updating else { return }
            self.ipState.send(lastState)
        }
    }
}
