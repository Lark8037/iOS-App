//
//  ConfigurationsManager+Connect.swift
//  Windscribe
//
//  Created by Ginder Singh on 2024-10-31.
//  Copyright © 2024 Windscribe. All rights reserved.
//

import Combine
import Foundation
import Network
import NetworkExtension
import Swinject

enum VPNConnectionState {
    case update(String), vpn(NEVPNStatus), validating, validated
}

extension ConfigurationsManager {
    /// Initiates an asynchronous VPN connection/reconnect process with the specified configuration parameters.
    ///
    /// This function attempts disconnect existing connect and to connect to a VPN server with the provided `locationID`, `proto`, and `port`,
    /// using custom VPN settings encapsulated within `VPNUserSettings`. The connection process is represented
    /// as a publisher that emits connection states (`State`) over time, allowing for progress updates, success, or failure.
    ///
    /// - Parameters:
    ///   - locationID: A `String` representing the unique identifier of the VPN server location to connect to. This could
    ///     be a specific server ID, a static IP ID, or a custom configuration ID, depending on the user's selection.
    ///   - proto: Protocol identifier to use for the connection (for example, `VPNProtocolType.wireGuard.identifier`).
    ///   - port: A `String` representing the port number  such as "443"
    ///   - vpnSettings: A `VPNUserSettings` object containing user-specific VPN configuration options such as allowLan
    ///   - stopActiveTunnelFirst: Stop the current tunnel before building the configuration. Pass `true` when that tunnel
    ///     just failed a connectivity test, so the configuration API calls don't go through it and time out.
    ///
    /// - Returns: An `AnyPublisher<State, Error>` publisher that emits values of type `State` over time, providing updates
    ///   on the current state of the connection (e.g., connecting, validating, connected). In the event of an error, the
    ///   publisher terminates with an `VPNConnectionErrors`.
    func connectAsync(locationID: String, proto requestedProto: String, port requestedPort: String, vpnSettings: VPNUserSettings, connectionType: ConnectionType = .user, stopActiveTunnelFirst: Bool = false) -> AnyPublisher<VPNConnectionState, Error> {
        // Every app-driven attempt passes here, so a hydra-fronted location never gets another protocol.
        let proto: String
        let port: String
        switch hydraConnectDecision(locationID: locationID, proto: requestedProto, port: requestedPort) {
        case .unfronted:
            proto = requestedProto
            port = requestedPort
        case let .wireGuard(wireGuardPort):
            proto = VPNProtocolType.wireGuard.identifier
            port = wireGuardPort
        case let .refuse(error):
            return Fail(error: error).eraseToAnyPublisher()
        }
        let progressPublisher = PassthroughSubject<VPNConnectionState, Error>()
        let attemptId = vpnSettings.connectionAttemptId
        var nextManager: NEVPNManager?
        var isCancelled = false
        let logProtocol = connectionLogProtocol(locationID: locationID, requested: proto)
        logger.logI("VPNLifecycle", "attempt_id=\(attemptId) stage=attempt.start protocol=\(logProtocol) connection_type=\(connectionType)")
        let validationTask = ConnectionValidationTask()
        let task = Task { [weak self] in
            guard let self = self else { return }
            do {
                try? await nextManager?.loadFromPreferences()

                if stopActiveTunnelFirst && hasActiveTunnel() {
                    self.logger.logI("VPNConfiguration", "Stopping the current tunnel before building configuration, it failed its connectivity test.")
                    try? await disconnectAllManagers()
                    guard !Task.isCancelled else { return }
                }

                progressPublisher.send(.update("Building configuration..."))
                let config = try await tryBuildingConfig(locationID: locationID, proto: proto, port: port, vpnSettings: vpnSettings)

                self.logger.logI("VPNLifecycle", "attempt_id=\(attemptId) stage=config.built result=success protocol=\(logProtocol)")
                self.logger.logI("VPNConfiguration", "Configuration built successfully \(config.description)")
                progressPublisher.send(.update("Configuration built successfully \(config.description)"))

                let correctedProtocolPort = checkForCustomConfig(config: config, proto: proto, port: port)
                let protocolName = correctedProtocolPort.protocolName
                let portName = correctedProtocolPort.portName

                let wrapperProtocol = VPNProtocolType.openVPNIdentifiers.contains(protocolName) ? TextsAsset.openVPN : protocolName
                self.logger.logI("VPNConfiguration", "Attempting connection: [Location: \(locationID) \(protocolName) \(portName) \(vpnSettings.description)")
                progressPublisher.send(.update("Attempting connection: [Location: \(locationID) \(protocolName) \(portName) \(vpnSettings.description)"))
                guard !Task.isCancelled else { return }
                self.logger.logI("VPNConfiguration", "disconnectExistingConnections")
                try await self.disconnectExistingConnections(proto: wrapperProtocol, progressPublisher: progressPublisher)

                guard !Task.isCancelled else { return }
                self.logger.logI("VPNConfiguration", "prepareNextManager")
                nextManager = try await self.prepareNextManager(proto: wrapperProtocol, progressPublisher: progressPublisher)

                try await Task.sleep(nanoseconds: 1_000_000_000)
                self.logger.logI("VPNConfiguration", "Building configuration.")
                progressPublisher.send(.update("Building configuration."))

                guard !Task.isCancelled else { return }

                self.logger.logI("VPNConfiguration", "Building NEVPNTunnelProtocol.")
                progressPublisher.send(.update("Building NEVPNTunnelProtocol."))
                guard let nextManager = nextManager else { return }
                try config.buildProtocol(settings: vpnSettings, manager: nextManager)

                self.logger.logI("VPNConfiguration", "Applying user settings.")
                progressPublisher.send(.update("Applying user settings."))
                config.applySettings(settings: vpnSettings, manager: nextManager)

                self.logger.logI("VPNConfiguration", "Saving configuration.")
                progressPublisher.send(.update("Saving configuration."))
                try await self.saveToPreferences(manager: nextManager)
                cacheTunnelManager(manager: nextManager)
                self.logger.logI("VPNLifecycle", "attempt_id=\(attemptId) stage=tunnel.start protocol=\(wrapperProtocol)")
                logStartingManager(nextManager, attemptId: attemptId)
                self.logger.logI("VPNConfiguration", "Starting VPN connection.")
                progressPublisher.send(.update("Starting VPN connection."))
                // Drop the previous node's identity until the new tunnel is up.
                self.bridgeAPI.setConnectedState(false)
                self.bridgeAPI.setCurrentNodeId(0)
                if wrapperProtocol == VPNProtocolType.wireGuard.identifier,
                   let providerSession = nextManager.connection as? NETunnelProviderSession {
                    // Launch options are the handoff point for correlating host and Network Extension logs.
                    try providerSession.startTunnel(options: ["activationAttemptId": attemptId as NSString])
                } else {
                    try nextManager.connection.startVPNTunnel()
                }

                self.delegate?.setActiveManager(with: VPNManagerType(from: wrapperProtocol))
                preferences.saveLastNodeId(config.nodeId)

                // Connection status and timeout logic
                progressPublisher.send(.update("Awaiting connection update."))
                let startTime = Date()
                let timerPublisher = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
                var cancellable: AnyCancellable?
                let maxTimeout = self.getMaxTimeout(proto: wrapperProtocol)
                var disconnectErrorFetchTracker = DisconnectErrorFetchTracker()

                cancellable = timerPublisher.sink { _ in
                    guard !isCancelled else {
                        progressPublisher.send(completion: .failure(CancellationError()))
                        cancellable?.cancel()
                        return
                    }

                    let elapsedTime = Date().timeIntervalSince(startTime)
                    let connectionStatus = nextManager.connection.status
                    let shouldFetchDisconnectError = disconnectErrorFetchTracker.shouldFetch(for: connectionStatus)
                    progressPublisher.send(.vpn(connectionStatus))

                    if connectionStatus == .connected {
                        self.logger.logI("VPNLifecycle", "attempt_id=\(attemptId) stage=tunnel.connected result=success")
                        progressPublisher.send(.update("Testing connectivity."))
                        progressPublisher.send(.validating)
                        cancellable?.cancel()
                        if connectionType == .emergency {
                            self.logger.logI("VPNLifecycle", "attempt_id=\(attemptId) stage=attempt.end result=success")
                            progressPublisher.send(completion: .finished)
                            return
                        }
                        Task {
                            await validationTask.run {
                                do {
                                    try await self.pinIPAndTestConnectivity(nodeId: config.nodeId) {
                                        return isCancelled
                                    }
                                    try Task.checkCancellation()
                                    guard !isCancelled else { throw CancellationError() }
                                    progressPublisher.send(.update("Connectivity test successful"))
                                    progressPublisher.send(.validated)
                                    self.logger.logI("VPNLifecycle", "attempt_id=\(attemptId) stage=attempt.end result=success")
                                    progressPublisher.send(completion: .finished)

                                    self.preferences.increaseConnectionCount()
                                } catch is CancellationError {
                                    return
                                } catch {
                                    self.logger.logE("VPNLifecycle", "attempt_id=\(attemptId) stage=attempt.end result=failure error_type=\(String(describing: type(of: error)))")
                                    try? await self.disableProfile(nextManager)
                                    await self.reloadManagers()
                                    progressPublisher.send(completion: .failure(error))
                                }
                            }
                        }
                    } else if elapsedTime >= maxTimeout {
                        progressPublisher.send(.update("Failed to connect: Timed out after \(Int(maxTimeout)) seconds"))
                        Task {
                            // Capture Network Extension/provider evidence before stop/disable tears it down.
                            let connectionError = await self.getConnectError(
                                manager: nextManager,
                                protocolName: wrapperProtocol,
                                attemptId: attemptId,
                                fallback: .timedOut
                            )
                            nextManager.connection.stopVPNTunnel()
                            do {
                                try await self.disableProfile(nextManager)
                            } catch {
                                self.logger.logE("VPNConfiguration", "Failed to disable profile after connection timeout: \(error).")
                            }
                            self.logger.logE("VPNLifecycle", "attempt_id=\(attemptId) stage=attempt.end result=failure error_type=\(String(describing: type(of: connectionError)))")
                            try? await self.waitForDisconnection(manager: nextManager)
                            progressPublisher.send(completion: .failure(connectionError))
                        }
                        cancellable?.cancel()
                    } else {
                        if shouldFetchDisconnectError {
                            Task {
                                do {
                                    try await self.lookForConnectFailure(
                                        manager: nextManager,
                                        protocolName: wrapperProtocol,
                                        attemptId: attemptId
                                    )
                                } catch {
                                    cancellable?.cancel()
                                    self.logger.logE("VPNLifecycle", "attempt_id=\(attemptId) stage=attempt.end result=failure error_type=\(String(describing: type(of: error)))")
                                    try await self.disableProfile(nextManager)
                                    progressPublisher.send(completion: .failure(error))
                                }
                            }
                        }
                        let parsedTime = "\(Int(elapsedTime)).\(Int(elapsedTime * 10.0) % 10)"
                        progressPublisher.send(.update("Attempting to connect... elapsed time: \(parsedTime) seconds"))
                    }
                }
            } catch where Task.isCancelled {
                return
            } catch let error {
                self.logger.logE("VPNLifecycle", "attempt_id=\(attemptId) stage=attempt.end result=failure error_type=\(String(describing: type(of: error)))")
                self.logger.logE("VPNConfiguration", "Failed connection with error: \(error).")
                progressPublisher.send(completion: .failure(error))
            }
        }
        return progressPublisher
            .handleEvents(receiveCancel: {
                self.logger.logI("VPNLifecycle", "attempt_id=\(attemptId) stage=attempt.end result=cancelled")
                self.logger.logI("VPNConfiguration", "Cancelling connection task.")
                task.cancel()
                isCancelled = true
                Task {
                    await validationTask.cancel()
                    try await self.disableProfile(self.getNextManager(proto: proto))
                }
            })
            .eraseToAnyPublisher()
    }

    /// The protocol a lifecycle log line names: a custom config's own protocol, otherwise the requested one.
    static func logProtocol(requested proto: String, targetType: ConnectionTargetType?, customConfigProtocol: String?) -> String {
        guard targetType == .custom, let customConfigProtocol, !customConfigProtocol.isEmpty else { return proto }
        return customConfigProtocol
    }

    // A custom config connects with the protocol in its file, whatever is selected for other locations.
    private func connectionLogProtocol(locationID: String, requested proto: String) -> String {
        let targetType = locationsManager.getConnectionTargetType(id: locationID)
        let customConfig = targetType == .custom
            ? customConfigRepository.getCustomConfig(fileId: locationsManager.getCustomId(location: locationID))
            : nil
        return Self.logProtocol(requested: proto, targetType: targetType, customConfigProtocol: customConfig?.protocolType)
    }

    private func checkForCustomConfig(config: VPNConfiguration, proto: String, port: String) -> ProtocolPort {
        if let config = config as? OpenVPNConfiguration {
            return ProtocolPort(protocolName: config.proto, portName: proto == VPNProtocolType.iKEv2.identifier ? "443" : port)
        } else if config is WireguardVPNConfiguration {
            return ProtocolPort(protocolName: VPNProtocolType.wireGuard.identifier, portName: proto == VPNProtocolType.iKEv2.identifier ? "443" : port)
        }
        return ProtocolPort(protocolName: proto, portName: port)
    }

    private func tryBuildingConfig(locationID: String,
                                   proto: String,
                                   port: String,
                                   vpnSettings: VPNUserSettings) async throws -> VPNConfiguration {
        let buildStartedAt = Date()
        do {
            do {
                return try await buildConfigWithTimeout(locationID: locationID, proto: proto, port: port, vpnSettings: vpnSettings)
            } catch where isAPIUnreachable(error) && hasActiveTunnel() {
                // The API calls go through the current tunnel. If it passes no traffic, they can't succeed until it stops.
                if Task.isCancelled { throw error }
                logger.logI("VPNConfiguration", "Building configuration failed while a tunnel is up, disconnecting it and retrying. \(error)")
                try? await disconnectAllManagers()
                return try await buildConfigWithTimeout(locationID: locationID, proto: proto, port: port, vpnSettings: vpnSettings)
            } catch where isAPIUnreachable(error) && stoppedTunnel(shortlyBefore: buildStartedAt) {
                // Calls sent while traffic moves off the stopped tunnel can time out. WSNet holds the retry until it finds an API host.
                if Task.isCancelled { throw error }
                logger.logI("VPNConfiguration", "Building configuration failed right after a tunnel stopped, retrying once. \(error)")
                return try await buildConfigWithTimeout(locationID: locationID, proto: proto, port: port, vpnSettings: vpnSettings)
            }
        } catch {
            throw classifyConfigurationError(
                error,
                protocolName: proto,
                attemptId: vpnSettings.connectionAttemptId
            )
        }
    }

    private func buildConfigWithTimeout(locationID: String,
                                        proto: String,
                                        port: String,
                                        vpnSettings: VPNUserSettings) async throws -> VPNConfiguration {
        let state = ConfigBuildTimeoutState()
        // The build runs in its own task, so cancelling the connect has to stop it here.
        let config: VPNConfiguration? = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                state.setContinuation(continuation)
                let buildTask = Task { [weak self] in
                    guard let self = self else { return }
                    do {
                        let config = try await self.buildConfig(location: locationID,
                                                                proto: proto,
                                                                port: port,
                                                                userSettings: vpnSettings)
                        state.resume(.success(config))
                    } catch {
                        state.resume(.failure(error))
                    }
                }
                state.setTask(buildTask)

                DispatchQueue.global().asyncAfter(deadline: .now() + 30) {
                    state.resume(.failure(VPNConfigurationErrors.connectionTimeout))
                }
            }
        } onCancel: {
            state.resume(.failure(CancellationError()))
        }
        guard let config else { throw VPNConfigurationErrors.connectionTimeout }
        return config
    }

    private func isAPIUnreachable(_ error: Error) -> Bool {
        if let apiError = error as? Errors {
            return apiError == .failOverFailed || apiError == .unknownError
        }
        return (error as? VPNConfigurationErrors) == .connectionTimeout
    }

    private func hasActiveTunnel() -> Bool {
        managers.contains { isRunning($0) }
    }

    private func isRunning(_ manager: NEVPNManager) -> Bool {
        manager.connection.status == .connected || manager.connection.status == .connecting
    }

    private func stoppedTunnel(shortlyBefore date: Date) -> Bool {
        guard let tunnelStoppedAt else { return false }
        return date.timeIntervalSince(tunnelStoppedAt) <= tunnelStopRetryWindow
    }

    func getGeneralConnectError() async -> VPNConfigurationErrors? {
        connectErrorLookupLock.lock()
        guard !isCheckingConnectError else {
            connectErrorLookupLock.unlock()
            logger.logI("VPNConfiguration", "Skipping concurrent last disconnect error lookup.")
            return nil
        }
        isCheckingConnectError = true
        connectErrorLookupLock.unlock()

        defer {
            connectErrorLookupLock.lock()
            isCheckingConnectError = false
            connectErrorLookupLock.unlock()
        }

        guard let activeManagerKey = preferences.getActiveManagerKey() else { return nil }
        await loadTunnelManagers()
        let managerType = VPNManagerType(from: activeManagerKey)
        guard let activeManager = getManager(for: managerType) else { return nil }
        let failure = await getConnectError(
            manager: activeManager,
            protocolName: managerType.username,
            attemptId: nil,
            fallback: .unknown
        )
        guard case let .classified(classified) = failure,
              classified.reason == .accountSessionInvalid || classified.reason == .accountLimitation else {
            return nil
        }
        return failure
    }

    private func getConnectError(manager: NEVPNManager,
                                 protocolName: String,
                                 attemptId: String?,
                                 fallback: ConnectionFailureReason,
                                 providerError: PacketTunnelProviderError? = nil) async -> VPNConfigurationErrors {
        var rawError: Error?
        if #available(iOS 16.0, tvOS 17.0, *) {
            do {
                try await manager.connection.fetchLastDisconnectError()
            } catch {
                rawError = error
            }
        }

        let providerFailure = providerError ?? {
            guard protocolName == VPNProtocolType.wireGuard.identifier,
                  let attemptId else { return nil }
            return PacketTunnelProviderError.consume(matching: attemptId)
        }()
        let failure = VPNFailureClassifier.classify(
            protocolName: protocolName,
            stage: fallback == .timedOut ? .timeout : .tunnel,
            error: rawError,
            providerError: providerFailure,
            disconnectReason: preferences.getDisconnectReason(),
            fallback: fallback
        )
        log(failure: failure, attemptId: attemptId)
        return .classified(failure)
    }

    private func lookForConnectFailure(manager: NEVPNManager,
                                       protocolName: String,
                                       attemptId: String) async throws {
        let providerError = protocolName == VPNProtocolType.wireGuard.identifier
            ? PacketTunnelProviderError.consume(matching: attemptId)
            : nil
        if providerError == nil {
            guard #available(iOS 16.0, tvOS 17.0, *) else { return }
        }
        guard providerError != nil || manager.connection.status == .disconnected || manager.connection.status == .invalid else {
            return
        }
        throw await getConnectError(
            manager: manager,
            protocolName: protocolName,
            attemptId: attemptId,
            fallback: .unknown,
            providerError: providerError
        )
    }

    /// Preserves non-WireGuard and handled API errors. Other WireGuard configuration failures
    /// become either a typed timeout or a registration/configuration fallback.
    private func classifyConfigurationError(_ error: Error,
                                            protocolName: String,
                                            attemptId: String) -> Error {
        guard protocolName == VPNProtocolType.wireGuard.identifier else { return error }
        let fallback: ConnectionFailureReason
        if let configurationError = error as? VPNConfigurationErrors,
           configurationError == .connectionTimeout {
            fallback = .timedOut
        } else {
            if let apiError = error as? Errors, apiError == .handled { return error }
            fallback = error is Errors ? .wireGuardRegistration : .wireGuardConfiguration
        }
        let failure = VPNFailureClassifier.classify(
            protocolName: protocolName,
            stage: .configuration,
            error: error,
            fallback: fallback
        )
        log(failure: failure, attemptId: attemptId)
        return VPNConfigurationErrors.classified(failure)
    }

    private func log(failure: VPNConnectionFailure, attemptId: String?) {
        let provider = failure.evidence.providerError?.rawValue ?? "none"
        let domain = failure.evidence.systemError?.domain ?? "none"
        let code = failure.evidence.systemError?.code ?? 0
        logger.logE(
            "VPNFailure",
            "attempt_id=\(attemptId ?? "none") protocol=\(failure.evidence.protocolName) stage=\(failure.evidence.stage.rawValue) reason=\(failure.reason) provider=\(provider) system_domain=\(domain) system_code=\(code)"
        )
    }

    /// Validate the tunnel before pinning, then refresh the displayed IP.
    private func pinIPAndTestConnectivity(nodeId: Int32, checkIsTaskCancelled: () -> Bool) async throws {
        try Task.checkCancellation()
        guard !checkIsTaskCancelled() else { throw CancellationError() }
        initBridgeApiIfNeeded(nodeId: nodeId)
        WSNet.instance().setIsConnectedToVpnState(true)
        // Let the protocol's routes settle; WSNet owns the test's retries and timeout budget.
        try await Task.sleep(nanoseconds: 500_000_000)
        do {
            try await ipRepository.getIp(useTunnelTest: true)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw VPNConfigurationErrors.connectivityTestFailed
        }
        try Task.checkCancellation()
        guard !checkIsTaskCancelled() else { throw CancellationError() }
        let ipPinningError = await pinIpIfNeeded()
        if ipPinningError != nil {
            showFailedPinIpTrigger.send()
        }
        Task {
            try? await ipRepository.getIp()
        }
    }

    private func initBridgeApiIfNeeded(nodeId: Int32) {
        guard !preferences.isCustomConfigSelected() else {
            bridgeAPI.setCurrentNodeId(0)
            bridgeAPI.setConnectedState(false)
            preferences.saveIgnorePinIP(status: false)
            return
        }
        bridgeAPI.setCurrentNodeId(nodeId)
        if !preferences.getIgnorePinIP() {
            bridgeAPI.setConnectedState(true)
        } else {
            preferences.saveIgnorePinIP(status: false)
        }
    }

    /// A node drops a pin when it removes a connection that went quiet (a sleeping phone sends no keepalives), and the
    /// tunnel comes back on a random IP without telling the app. Pins the selected IP again when the shown exit IP no
    /// longer matches it, then refreshes the shown IP.
    func restorePinIfLost() async {
        guard let pinnedIp = Self.lostPin(exitIp: ipRepository.currentIp.value,
                                          pinnedIp: preferences.getLastSelectedPinnedIp(),
                                          isCustomConfig: preferences.isCustomConfigSelected(),
                                          isBridgeReady: bridgeApiRepository.isReady) else {
            return
        }
        logger.logI("ConfigurationsManager", "Exit IP no longer matches the pinned IP \(pinnedIp.redactedIP), pinning again")
        if await pinIpIfNeeded() != nil {
            showFailedPinIpTrigger.send()
            return
        }
        try? await ipRepository.getIp()
    }

    /// The pinned IP to restore, or nil when the pin holds or can't be checked. Only IPv4 exits are compared: pins
    /// are IPv4, and an IPv6 exit would never match.
    static func lostPin(exitIp: String?, pinnedIp: String?, isCustomConfig: Bool, isBridgeReady: Bool) -> String? {
        guard !isCustomConfig, isBridgeReady,
              let pinnedIp, let exitIp, IPv4Address(exitIp) != nil,
              exitIp != pinnedIp else {
            return nil
        }
        return pinnedIp
    }

    /// Pin IP if there is one selected. Returns error on failure, nil otherwise.
    private func pinIpIfNeeded() async -> Error? {
        guard !preferences.isCustomConfigSelected(),
              let pinnedIp = preferences.getLastSelectedPinnedIp() else {
            return nil
        }
        logger.logI("ConfigurationsManager","Bridge API - WSNEt - Pinning IP: \(pinnedIp)")
        do {
            _ = try await api.pinIp(ip: pinnedIp)
            logger.logI("ConfigurationsManager", "IP pinned successfully")
            return nil
        } catch {
            logger.logE("ConfigurationsManager","Failed to pin IP: \(error)")
            return error
        }
    }

    /// Initiates an asynchronous VPN disconnection process for any active VPN managers.
    ///
    /// - Returns: An `AnyPublisher<State, Error>` publisher that emits `State` values over time, allowing for progress
    ///   updates throughout the disconnection process. If an error occurs during disconnection, the publisher terminates
    ///   with an `Error`.
    /// ### Disconnection Process
    /// 1. **Retrieve Active VPN Managers**: Attempts to retrieve all available VPN managers.
    /// 2. **Start Disconnection for Each Active Manager**:
    ///     - Disables `includeAllNetworks` and `isOnDemandEnabled` in the manager's protocol configuration.
    ///     - Saves the changes to preferences and stops the VPN tunnel.
    ///     - Waits until the disconnection process completes for each manager.
    ///
    /// - Parameters:
    ///     - State: Represents disconnection states (e.g., updating status messages).
    ///
    /// - Throws: This function emits errors for disconnection failures, which are passed to the publisher's error handler.
    ///
    func disconnectAsync() -> AnyPublisher<VPNConnectionState, Error> {
        let progressPublisher = PassthroughSubject<VPNConnectionState, Error>()
        Task {
            progressPublisher.send(.update("Retrieving active VPN manager..."))
            do {
                try await disconnectAllManagers(progressPublisher: progressPublisher)
                progressPublisher.send(.update("VPN disconnection finished."))
                progressPublisher.send(completion: .finished)
            } catch {
                progressPublisher.send(.update("VPN disconnection failed with error: \(error.localizedDescription)."))
                progressPublisher.send(completion: .failure(error))
            }
        }
        return progressPublisher.eraseToAnyPublisher()
    }

    /// Turn off include all networks and on demand on every manager, then stop its tunnel.
    private func disconnectAllManagers(progressPublisher: PassthroughSubject<VPNConnectionState, Error>? = nil) async throws {
        let managers = (try? await getAllManagers()) ?? []
        for activeManager in managers {
            progressPublisher?.send(.update("Active VPN manager found, starting disconnection process..."))
            let wasRunning = isRunning(activeManager)
#if os(iOS)
            activeManager.protocolConfiguration?.includeAllNetworks = false
#endif
            activeManager.isOnDemandEnabled = false
            try await saveToPreferences(manager: activeManager)
            activeManager.connection.stopVPNTunnel()
            try? await waitForDisconnection(manager: activeManager)
            if wasRunning {
                tunnelStoppedAt = Date()
            }
            progressPublisher?.send(.update("VPN disconnection initiated."))
        }
    }

    /// Disconnect all connected managers except one being used for next protocol.
    /// Remove any on demand rules to avoid reconnect from this protocol after disconnect.
    private func disconnectExistingConnections(proto: String, progressPublisher: PassthroughSubject<VPNConnectionState, Error>) async throws {
        let managers = await getOtherManagers(proto: proto)
        for other in managers {
            try? await other.loadFromPreferences()

            let managerName = getManagerName(from: other)
            progressPublisher.send(.update("Existing config: [\(managerName) Enabled: \(other.isEnabled) Status: \(other.connection.status)]"))
            if other.connection.status == .connected || other.connection.status == .connecting {
                progressPublisher.send(.update("Stopping other connection from \(managerName)"))
                other.connection.stopVPNTunnel()
                try? await waitForDisconnection(manager: other)
            }
            other.isEnabled = false
            other.isOnDemandEnabled = false
            other.onDemandRules = []
            try? await saveToPreferences(manager: other)
        }
    }

    /// Load vpn manager for the protocol, stop any existing connection and disable it.
    private func prepareNextManager(proto: String, progressPublisher: PassthroughSubject<VPNConnectionState, Error>) async throws -> NEVPNManager {
        progressPublisher.send(.update("Fetching next VPN manager for \(proto)"))
        let nextManager = await getNextManager(proto: proto)
        try await nextManager.loadFromPreferences()
        if nextManager.connection.status == .connected || nextManager.connection.status == .connecting {
            nextManager.connection.stopVPNTunnel()
            try? await waitForDisconnection(manager: nextManager)
            try await nextManager.loadFromPreferences()
        }
        try await disableProfile(nextManager)
        return nextManager
    }

    /// Block untill disconnect event is received.
    private func waitForDisconnection(manager: NEVPNManager) async throws {
        let startTime = Date()
        while manager.connection.status != .disconnected {
            if Date().timeIntervalSince(startTime) > disconnectWaitTimeout {
                break
            }
            try await Task.sleep(nanoseconds: 500_000_000)
        }
    }

    /// Disable VPN configuration
    private func disableProfile(_ manager: NEVPNManager) async throws {
        var includesAllNetworks: Bool? = false
#if os(iOS)
        includesAllNetworks = manager.protocolConfiguration?.includeAllNetworks
#endif
        if  includesAllNetworks == true || manager.isEnabled || manager.isOnDemandEnabled {
            try? await manager.loadFromPreferences()

            manager.isEnabled = false
            manager.isOnDemandEnabled = false
#if os(iOS)
            manager.protocolConfiguration?.includeAllNetworks = false
#endif
            try await saveToPreferences(manager: manager)
        }
    }
}

struct DisconnectErrorFetchTracker {
    private var previousStatus: NEVPNStatus?
    private var didFetchDisconnectError = false

    mutating func shouldFetch(for status: NEVPNStatus) -> Bool {
        defer { previousStatus = status }

        guard !didFetchDisconnectError,
              status == .disconnected,
              let previousStatus,
              previousStatus != .disconnected else {
            return false
        }

        didFetchDisconnectError = true
        return true
    }
}

private actor ConnectionValidationTask {
    private var task: Task<Void, Never>?
    private var isCancelled = false

    func run(_ operation: @escaping () async -> Void) {
        guard !isCancelled else { return }
        task = Task { await operation() }
    }

    func cancel() {
        isCancelled = true
        task?.cancel()
        task = nil
    }
}

// The first result wins (the build, the timeout or a cancelled connect) and stops the build task.
// A cancellation can arrive before the continuation exists; it is then resumed as soon as it is set.
private final class ConfigBuildTimeoutState: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<VPNConfiguration?, Error>?

    private var continuation: CheckedContinuation<VPNConfiguration?, Error>?
    private var task: Task<Void, Never>?

    func setContinuation(_ continuation: CheckedContinuation<VPNConfiguration?, Error>) {
        lock.lock()
        guard let result else {
            self.continuation = continuation
            lock.unlock()
            return
        }
        lock.unlock()
        continuation.resume(with: result)
    }

    func setTask(_ task: Task<Void, Never>) {
        lock.lock()
        guard result == nil else {
            lock.unlock()
            task.cancel()
            return
        }
        self.task = task
        lock.unlock()
    }

    func resume(_ result: Result<VPNConfiguration?, Error>) {
        lock.lock()
        guard self.result == nil else {
            lock.unlock()
            return
        }
        self.result = result
        let continuation = continuation
        let task = task
        self.continuation = nil
        self.task = nil
        lock.unlock()

        task?.cancel()
        continuation?.resume(with: result)
    }
}
