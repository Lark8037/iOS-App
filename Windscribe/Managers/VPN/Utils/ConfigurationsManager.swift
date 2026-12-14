//
//  ConfigurationsManager.swift
//  Windscribe
//
//  Created by Andre Fonseca on 22/10/2024.
//  Copyright © 2024 Windscribe. All rights reserved.
//

import Foundation
import NetworkExtension
import Combine
import Swinject

protocol ConfigurationsManagerDelegate: AnyObject {
    var showFailedPinIpTrigger: PassthroughSubject<Void, Never> { get }

    func configureForConnectionState()
    func setActiveManager(with type: VPNManagerType?)
}

class ConfigurationsManager {
    let logger: FileLogger // = Assembler.resolve(FileLogger.self)
    let keychainDb: KeyChainDatabase // = Assembler.resolve(KeyChainDatabase.self)
    let fileDatabase: FileDatabase // = Assembler.resolve(FileDatabase.self)
    let advanceRepository: AdvanceRepository
    let wgRepository: WireguardConfigRepository
    let wgCredentials: WgCredentials
    let preferences: Preferences
    let locationsManager: LocationsManager
    let ipRepository: IPRepository
    let userSessionRepository: UserSessionRepository
    let locationListRepository: LocationListRepository
    let bridgeAPI: WSNetBridgeAPIType
    let bridgeApiRepository: BridgeApiRepository
    let credentialsRepository: CredentialsRepository
    let staticIpRepository: StaticIpRepository
    let customConfigRepository: CustomConfigRepository
    let antiCensorshipRepository: AntiCensorshipRepository
    var api: APIManager {
        return Assembler.resolve(APIManager.self)
    }

    weak var delegate: ConfigurationsManagerDelegate?

    private var _managers: [NEVPNManager] = []
    private let managersLock = NSLock()
    var managers: [NEVPNManager] {
        get {
            managersLock.withLock { _managers }
        }
        set {
            managersLock.withLock {
                // Retain old managers temporarily to prevent premature deallocation
                let oldManagers = _managers
                _managers = newValue
                // Keep reference to old managers until after lock is released
                withExtendedLifetime(oldManagers) {}
            }
        }
    }
    var showFailedPinIpTrigger = PassthroughSubject<Void, Never>()
    var reloadManagersTrigger = CurrentValueSubject<Void, Never>(())
    var cancellables = Set<AnyCancellable>()

    // Prevents concurrent reloadManagers calls
    private let reloadLock = NSLock()
    private var isReloading = false

    // Prevents foreground disconnect-error polling from racing manager reload/recreate.
    let connectErrorLookupLock = NSLock()
    var isCheckingConnectError = false

    private var initialTunnelManagersLoadTask: Task<Void, Never>?

    /// Tracks all node hostnames that failed during current location session
    /// Cleared when location changes, protocol changes, or connection succeeds
    var failedServerHostnames: Set<String> = []

    /// Tracks current location ID to detect location changes and clear failed servers
    private var lastLocationId: String?

    /// Tracks current protocol to detect protocol changes during failover and clear failed servers
    /// This allows different protocols to try the same servers that failed with previous protocols
    var currentConnectionProtocol: String = ""

    /// Wait for disconnect event after manager is disabled.
    let disconnectWaitTimeout = 5.0

    /// A config build that starts this soon after a tunnel stopped is retried once if it can't reach the API.
    let tunnelStopRetryWindow = 5.0

    /// When a running tunnel was last stopped.
    var tunnelStoppedAt: Date? {
        get { tunnelStopLock.withLock { _tunnelStoppedAt } }
        set { tunnelStopLock.withLock { _tunnelStoppedAt = newValue } }
    }
    private var _tunnelStoppedAt: Date?
    private let tunnelStopLock = NSLock()

    /// Max timeout for each connection.
    func getMaxTimeout(proto: String) -> Double {
        if proto == TextsAsset.openVPN {
            return 30
        } else {
            return 20
        }
    }

    /// NETunnelProvider mangers safe for concurrent use.
    var wgTunnelManager: NETunnelProviderManager?
    var opTunnelManager: NETunnelProviderManager?
    private let tunnelManagerLock = NSLock()

    init(logger: FileLogger,
         keychainDb: KeyChainDatabase,
         fileDatabase: FileDatabase,
         advanceRepository: AdvanceRepository,
         wgRepository: WireguardConfigRepository,
         wgCredentials: WgCredentials,
         preferences: Preferences,
         locationsManager: LocationsManager,
         ipRepository: IPRepository,
         userSessionRepository: UserSessionRepository,
         locationListRepository: LocationListRepository,
         bridgeAPI: WSNetBridgeAPIType,
         bridgeApiRepository: BridgeApiRepository,
         credentialsRepository: CredentialsRepository,
         staticIpRepository: StaticIpRepository,
         customConfigRepository: CustomConfigRepository,
         antiCensorshipRepository: AntiCensorshipRepository) {
        self.logger = logger
        self.customConfigRepository = customConfigRepository
        self.keychainDb = keychainDb
        self.fileDatabase = fileDatabase
        self.advanceRepository = advanceRepository
        self.wgRepository = wgRepository
        self.wgCredentials = wgCredentials
        self.preferences = preferences
        self.locationsManager = locationsManager
        self.ipRepository = ipRepository
        self.userSessionRepository = userSessionRepository
        self.locationListRepository = locationListRepository
        self.bridgeAPI = bridgeAPI
        self.bridgeApiRepository = bridgeApiRepository
        self.credentialsRepository = credentialsRepository
        self.staticIpRepository = staticIpRepository
        self.antiCensorshipRepository = antiCensorshipRepository
        initialTunnelManagersLoadTask = Task { await loadTunnelManagers() }
        load()
    }

    /// Load OpenVPN and wireguard managers if already configured
    func loadTunnelManagers() async {
        let tunnels: [NETunnelProviderManager]? = await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                NETunnelProviderManager.loadAllFromPreferences { tunnels, error in
                    if let error = error {
                        self.logger.logE("VPNConfiguration", "Failed loading tunnel managers: \(error)")
                        continuation.resume(returning: nil)
                        return
                    }
                    continuation.resume(returning: tunnels ?? [])
                }
            }
        }

        guard let tunnels = tunnels else { return }
        tunnelManagerLock.withLock {
            let loadedWireGuard = tunnels.first { $0.protocolConfiguration?.username == VPNProtocolType.wireGuard.identifier }
            let loadedOpenVPN = tunnels.first { $0.protocolConfiguration?.username == TextsAsset.openVPN }
            logCachedManagerReplacement(name: VPNProtocolType.wireGuard.identifier, cached: wgTunnelManager, loaded: loadedWireGuard)
            logCachedManagerReplacement(name: TextsAsset.openVPN, cached: opTunnelManager, loaded: loadedOpenVPN)
            wgTunnelManager = loadedWireGuard
            opTunnelManager = loadedOpenVPN
        }
    }

    /// Records when a reload swaps a cached tunnel manager for a different instance. Status
    /// notifications come from the started instance, so a swap can leave it untracked.
    private func logCachedManagerReplacement(name: String,
                                             cached: NETunnelProviderManager?,
                                             loaded: NETunnelProviderManager?) {
        guard let cached, cached !== loaded else { return }
        let loadedId = loaded.map { managerId($0) } ?? "none"
        logger.logI("VPNConfiguration",
                    "Tunnel manager cache replaced: manager=\(name) old=\(managerId(cached)) new=\(loadedId) old_status=\(cached.connection.status.rawValue)")
    }

    /// Short per-instance identifier for correlating manager instances across log lines.
    func managerId(_ manager: NEVPNManager) -> String {
        String(UInt(bitPattern: ObjectIdentifier(manager).hashValue), radix: 16)
    }

    /// Records which manager instance is starting the tunnel, and whether the status lookup reads it.
    func logStartingManager(_ manager: NEVPNManager, attemptId: String) {
        let cached: String = tunnelManagerLock.withLock {
            switch manager.protocolConfiguration?.username {
            case VPNProtocolType.wireGuard.identifier: return "\(manager === wgTunnelManager)"
            case TextsAsset.openVPN: return "\(manager === opTunnelManager)"
            default: return "n/a"
            }
        }
        let tracked = managers.contains { $0 === manager }
        logger.logI("VPNConfiguration",
                    "attempt_id=\(attemptId) Starting manager: manager=\(getManagerName(from: manager)) id=\(managerId(manager)) cached=\(cached) tracked=\(tracked)")
    }

    /// Caches the OpenVPN or WireGuard manager that just saved its configuration, replacing any other
    /// instance. Saving a WireGuard configuration deletes the keychain item older instances reference,
    /// so the status lookup must read the instance that saved it.
    func cacheTunnelManager(manager: NEVPNManager) {
        guard let tunnelManager = manager as? NETunnelProviderManager else { return }
        tunnelManagerLock.withLock {
            switch manager.protocolConfiguration?.username {
            case TextsAsset.openVPN:
                logCachedManagerReplacement(name: TextsAsset.openVPN, cached: opTunnelManager, loaded: tunnelManager)
                opTunnelManager = tunnelManager
            case VPNProtocolType.wireGuard.identifier:
                logCachedManagerReplacement(name: VPNProtocolType.wireGuard.identifier, cached: wgTunnelManager, loaded: tunnelManager)
                wgTunnelManager = tunnelManager
            default:
                break
            }
        }
    }

    private func load() {
        reloadManagersTrigger.sink { [weak self] _ in
            Task {
                await self?.reloadManagers()
            }
        }.store(in: &cancellables)
    }

    func reloadManagers() async {
        // Prevent concurrent reloads that could cause deallocation issues
        reloadLock.lock()
        guard !isReloading else {
            reloadLock.unlock()
            return
        }
        isReloading = true
        reloadLock.unlock()

        defer {
            reloadLock.lock()
            isReloading = false
            reloadLock.unlock()
        }

        managers = (try? await getAllManagers()) ?? []
        delegate?.configureForConnectionState()
    }

    private func getNEVPNManager() async throws -> NEVPNManager {
        let manager = NEVPNManager.shared()
        try await manager.loadFromPreferences()
        if manager.protocolConfiguration == nil {
            throw AppIntentError.VPNNotConfigured
        }
        return manager
    }

    func getAllManagers() async throws -> [NEVPNManager] {
        await initialTunnelManagersLoadTask?.value

        var providers: [NEVPNManager] = await [try? getNEVPNManager()].compactMap { $0 }
        tunnelManagerLock.withLock {
            if let wgTunnelManager = wgTunnelManager {
                providers.append(wgTunnelManager)
            }
            if let opTunnelManager = opTunnelManager {
                providers.append(opTunnelManager)
            }
        }
        guard providers.count > 0 else { throw AppIntentError.VPNNotConfigured }
        return providers
    }

    func isManagerConfigured(for manager: NEVPNManager) -> Bool {
        if [TextsAsset.openVPN, VPNProtocolType.wireGuard.identifier].contains(manager.protocolConfiguration?.username) {
            return true
        }
        return manager.protocolConfiguration?.username != nil
    }

    func getConfiguredManager() async throws -> NEVPNManager? {
        try? await getAllManagers().first { isManagerConfigured(for: $0) }
    }

    func remove(manager: NEVPNManager) async {
        clearCachedTunnelManager(manager)
        try? await manager.removeFromPreferences()
        try? await manager.loadFromPreferences()
        reloadManagersTrigger.send(())
    }

    private func clearCachedTunnelManager(_ manager: NEVPNManager) {
        tunnelManagerLock.withLock {
            let username = manager.protocolConfiguration?.username
            if manager === wgTunnelManager || username == VPNProtocolType.wireGuard.identifier {
                wgTunnelManager = nil
            }

            if manager === opTunnelManager || username == TextsAsset.openVPN {
                opTunnelManager = nil
            }
        }
    }

    func saveToPreferences(manager: NEVPNManager) async throws {
        try await manager.saveToPreferences()
        try await manager.loadFromPreferences()
        reloadManagersTrigger.send(())
    }

    func isIKEV2(manager: NEVPNManager) -> Bool {
        return manager.protocolConfiguration is NEVPNProtocolIKEv2
    }

    func isWireguard(manager: NEVPNManager) -> Bool {
        return manager.protocolConfiguration?.username == VPNProtocolType.wireGuard.identifier
    }

    func isOpenVPN(manager: NEVPNManager) -> Bool {
        return manager.protocolConfiguration?.username == TextsAsset.openVPN
    }

    func iKEV2Manager() -> NEVPNManager? {
        managers.first { isIKEV2(manager: $0) }
    }

    func wireguardManager() -> NEVPNManager? {
        managers.first { isWireguard(manager: $0) }
    }

    func openVPNdManager() -> NEVPNManager? {
        managers.first { isOpenVPN(manager: $0) }
    }

    func getManager(for type: VPNManagerType) -> NEVPNManager? {
        switch type {
        case .iKEV2: iKEV2Manager()
        case .wg: wireguardManager()
        case .openVPN: openVPNdManager()
        }
    }

    private func currentManagerMap() async -> [String: NEVPNManager] {
        var managerMap = [String: NEVPNManager]()
        // Not sure if this needs to do getAllManagers, I think just accessing the `managers` would do
        guard let managers = try? await getAllManagers() else {
            return managerMap
        }
        for manager in managers {
            switch manager.protocolConfiguration {
            case is NEVPNProtocolIKEv2:
                managerMap[VPNProtocolType.iKEv2.identifier] = manager
            case let tunnelProtocol as NETunnelProviderProtocol where tunnelProtocol.username == TextsAsset.openVPN:
                managerMap[TextsAsset.openVPN] = manager
            case let tunnelProtocol as NETunnelProviderProtocol where tunnelProtocol.username == VPNProtocolType.wireGuard.identifier:
                managerMap[VPNProtocolType.wireGuard.identifier] = manager
            default:
                break
            }
        }
        return managerMap
    }

    func getNextManager(proto: String) async -> NEVPNManager {
        let map = await currentManagerMap()
        if map.keys.contains(proto) {
            return map[proto]!
        }
        if proto == VPNProtocolType.iKEv2.identifier {
            return NEVPNManager.shared()
        } else {
            return NETunnelProviderManager()
        }
    }

    func getOtherManagers(proto: String) async -> [NEVPNManager] {
        let map = await currentManagerMap().filter { $0.key != proto }
        return map.map { $0.value }
    }

    func getManagerName(from manager: NEVPNManager) -> String {
        if let username = manager.protocolConfiguration?.username {
            if username == VPNProtocolType.wireGuard.identifier || username == TextsAsset.openVPN {
                return username
            }
            return VPNProtocolType.iKEv2.identifier
        }
        return ""
    }

    func updateOnDemandRules(manager: NEVPNManager, onDemandRules: [NEOnDemandRule]) async {
        try? await manager.loadFromPreferences()

        manager.onDemandRules?.removeAll()
        manager.onDemandRules = onDemandRules
        try? await saveToPreferences(manager: manager)
    }

    func setOnDemandMode(_ status: Bool, for manager: NEVPNManager?) {
        guard let manager = manager else { return }
        Task {
            guard (try? await manager.loadFromPreferences()) != nil else { return }
            manager.isOnDemandEnabled = status
            try? await saveToPreferences(manager: manager)
        }
    }

    func reset(manager: NEVPNManager?) async {
        guard let manager = manager else { return }

        try? await manager.loadFromPreferences()

        manager.isOnDemandEnabled = false
        manager.isEnabled = false
        #if os(iOS)
            manager.protocolConfiguration?.includeAllNetworks = false
        #endif
        if (try? await saveToPreferences(manager: manager)) != nil,
           [NEVPNStatus.connected, NEVPNStatus.connecting].contains(manager.connection.status) {
            manager.connection.stopVPNTunnel()
        }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
    }

    // MARK: - Failed Node Tracking

    /// Adds the failed node hostname to the exclusion list for current location session.
    /// A custom config has no node of ours; the last node belongs to an earlier location and is left alone.
    func updateFailedNode(locationID: String) {
        guard locationsManager.getConnectionTargetType(id: locationID) != .custom,
              let hostname = preferences.getLastNodeIP() else { return }
        failedServerHostnames.insert(hostname)
        logger.logI("ConfigurationsManager", "Added failed node: \(hostname), total failed: \(failedServerHostnames.count)")
    }

    /// Clears all failed servers and resets protocol tracking (called on success, location change, or protocol change)
    func clearFailedServers() {
        if !failedServerHostnames.isEmpty {
            logger.logI("ConfigurationsManager", "Cleared \(failedServerHostnames.count) failed servers")
            failedServerHostnames.removeAll()
            currentConnectionProtocol = ""  // Reset protocol tracking for fresh start
        }
    }

    /// Clears failed servers if location has changed
    func clearFailedServersIfLocationChanged(currentLocationId: String) {
        if lastLocationId != currentLocationId {
            logger.logI("ConfigurationsManager", "Location changed from \(lastLocationId ?? "nil") to \(currentLocationId)")
            clearFailedServers()
            lastLocationId = currentLocationId
        }
    }
}
