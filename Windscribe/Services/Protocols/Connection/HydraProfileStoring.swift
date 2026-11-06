//
//  HydraProfileStoring.swift
//  Windscribe
//
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation

/// The one hydra profile the user imported. A profile file is validated once, at import; the app then saves and
/// loads its own `HydraProfile`.
protocol HydraProfileStoring: Sendable {
    /// The saved profile, or nil when there is none or it can't be decoded. Connections go direct without one.
    func loadProfile() -> HydraProfile?

    /// Whether a profile is saved that this app can't decode, so settings can say it's not in use and offer Remove.
    func hasUnusableProfile() -> Bool

    /// Validates the profile file `data` and replaces the saved profile with it.
    /// - Throws: `HydraProfileError`. The previous profile is kept.
    @discardableResult
    func importProfile(data: Data) throws -> HydraProfile

    func removeProfile()
}

/// Adapter over the shared `Preferences`, so settings and the WireGuard config builder read the same profile.
final class HydraProfileStore: HydraProfileStoring, Sendable {
    private let preferences: Preferences
    private let logger: FileLogger

    init(preferences: Preferences, logger: FileLogger) {
        self.preferences = preferences
        self.logger = logger
    }

    func loadProfile() -> HydraProfile? {
        guard let json = preferences.getHydraProfile() else {
            return nil
        }
        guard let profile = HydraProfile.saved(json) else {
            logger.logE("HydraProfile", "The saved hydra profile can't be decoded; not using it")
            return nil
        }
        return profile
    }

    @discardableResult
    func importProfile(data: Data) throws -> HydraProfile {
        let profile = try HydraProfileFile.parse(data).profile
        guard let json = profile.savedJSON else {
            throw HydraProfileError.notJSON
        }
        preferences.saveHydraProfile(json)
        logger.logI("HydraProfile", "Imported a hydra profile with \(profile.fronts.count) front(s)")
        return profile
    }

    func hasUnusableProfile() -> Bool {
        guard let json = preferences.getHydraProfile() else {
            return false
        }
        return HydraProfile.saved(json) == nil
    }

    func removeProfile() {
        preferences.saveHydraProfile(nil)
        logger.logI("HydraProfile", "Removed the hydra profile")
    }
}

/// Moves a live connection onto or off a hydra front when the imported profile changes.
protocol HydraReconnecting: Sendable {
    /// Reconnects when the connected location's front differs between `old` and `new`; otherwise does nothing.
    func profileChanged(from old: HydraProfile?, to new: HydraProfile?) async
}

/// Adapter over the legacy location, VPN state and protocol managers.
final class HydraReconnector: HydraReconnecting, Sendable {
    private let locationsManager: LocationsManager
    private let vpnStateRepository: VPNStateRepository
    private let protocolManager: ProtocolManagerType
    private let logger: FileLogger

    init(locationsManager: LocationsManager,
         vpnStateRepository: VPNStateRepository,
         protocolManager: ProtocolManagerType,
         logger: FileLogger) {
        self.locationsManager = locationsManager
        self.vpnStateRepository = vpnStateRepository
        self.protocolManager = protocolManager
        self.logger = logger
    }

    func profileChanged(from old: HydraProfile?, to new: HydraProfile?) async {
        guard vpnStateRepository.isConnected(),
              locationsManager.getConnectionTargetType() == .server,
              let datacenter = try? locationsManager.getLocationDatacenter(from: locationsManager.getLastConnectionTarget()).1,
              old?.front(forDatacenter: datacenter.id) != new?.front(forDatacenter: datacenter.id) else {
            return
        }
        logger.logI("HydraProfile", "The hydra profile changed the route to \(datacenter.city); reconnecting")
        await protocolManager.refreshProtocolsForLocationChange()
    }
}
