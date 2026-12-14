//
//  HydraProfileStoreTests.swift
//  WindscribeTests
//
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import NetworkExtension
import XCTest
@testable import Windscribe

final class HydraProfileStoreTests: XCTestCase {
    private var preferences: MockPreferences!
    private var logger: MockLogger!
    private var store: HydraProfileStore!

    override func setUp() {
        super.setUp()
        preferences = MockPreferences()
        logger = MockLogger()
        store = HydraProfileStore(preferences: preferences, logger: logger)
    }

    override func tearDown() {
        store = nil
        logger = nil
        preferences = nil
        super.tearDown()
    }

    func testImportSavesTheAppsProfile() throws {
        let profile = try store.importProfile(data: Data(Self.profileA.utf8))

        XCTAssertEqual(profile.hydraId, "a")
        XCTAssertEqual(profile.front(forDatacenter: 12)?.entryPort, "443")
        XCTAssertEqual(HydraProfile.saved(preferences.mockHydraProfile), profile)
        XCTAssertEqual(store.loadProfile(), profile)
    }

    func testImportReplacesThePreviousProfile() throws {
        try store.importProfile(data: Data(Self.profileA.utf8))
        try store.importProfile(data: Data(Self.profileB.utf8))

        XCTAssertEqual(store.loadProfile()?.hydraId, "b")
    }

    func testRejectedImportKeepsThePreviousProfile() throws {
        try store.importProfile(data: Data(Self.profileA.utf8))
        let withKey = Self.profileB.replacingOccurrences(of: "\"entry_port\": 443",
                                                         with: "\"entry_port\": 443, \"PrivateKey\": \"x\"")

        let saved = preferences.mockHydraProfile

        XCTAssertThrowsError(try store.importProfile(data: Data(withKey.utf8))) { error in
            XCTAssertEqual(error as? HydraProfileError, .front(1, .unknownField("PrivateKey")))
        }
        XCTAssertEqual(preferences.mockHydraProfile, saved)
        XCTAssertEqual(store.loadProfile()?.hydraId, "a")
    }

    func testLoadIsNotValidatedAgain() throws {
        // Validated once, at import: what the app saved loads as is.
        let saved = HydraProfile(hydraId: "a", fronts: [HydraFront(datacenter: "not a hostname", datacenterId: 12,
                                                                   entryIp: "203.0.113.5", entryPort: "443")])
        preferences.mockHydraProfile = saved.savedJSON

        XCTAssertEqual(store.loadProfile(), saved)
        XCTAssertTrue(logger.errorMessages.isEmpty)
    }

    func testASavedProfileThatCannotBeDecodedIsNotUsed() {
        // A later app that can't decode an earlier save: no profile, so settings show none and connects go direct.
        preferences.mockHydraProfile = "not json"

        XCTAssertNil(store.loadProfile())
        XCTAssertEqual(preferences.mockHydraProfile, "not json")
        XCTAssertEqual(logger.errorMessages, ["The saved hydra profile can't be decoded; not using it"])
        XCTAssertTrue(store.hasUnusableProfile())
    }

    func testOnlyASavedProfileThatCannotBeDecodedIsUnusable() throws {
        XCTAssertFalse(store.hasUnusableProfile())
        try store.importProfile(data: Data(Self.profileA.utf8))
        XCTAssertFalse(store.hasUnusableProfile())
        preferences.mockHydraProfile = "not json"
        store.removeProfile()
        XCTAssertFalse(store.hasUnusableProfile())
    }

    func testImportRefusesAVersion1ProfileAndKeepsThePreviousOne() throws {
        try store.importProfile(data: Data(Self.profileA.utf8))

        let saved = preferences.mockHydraProfile

        XCTAssertThrowsError(try store.importProfile(data: Data(Self.versionOne.utf8))) { error in
            XCTAssertEqual(error as? HydraProfileError, .serverFrontVersion)
            XCTAssertEqual(error.localizedDescription,
                           "This hydra profile is from an older hydra and names one server; ask for a new one")
        }
        XCTAssertEqual(preferences.mockHydraProfile, saved)
    }

    func testLoadWithoutAProfile() {
        XCTAssertNil(store.loadProfile())
        XCTAssertTrue(logger.errorMessages.isEmpty)
    }

    func testRemoveClearsTheProfile() throws {
        try store.importProfile(data: Data(Self.profileA.utf8))

        store.removeProfile()

        XCTAssertNil(preferences.mockHydraProfile)
        XCTAssertNil(store.loadProfile())
    }

    // MARK: - Helpers

    private static let profileA = """
    {"version": 2, "kind": "windscribe.hydra.profile", "hydra_id": "a",
     "fronts": [{"datacenter": "yyz-12-wg.example.com", "datacenter_id": 12, "exit_port": 443,
                 "entry_ip": "203.0.113.5", "entry_port": 443}]}
    """

    private static let profileB = """
    {"version": 2, "kind": "windscribe.hydra.profile", "hydra_id": "b",
     "fronts": [{"datacenter": "lhr-3-wg.example.com", "datacenter_id": 3, "exit_port": 443,
                 "entry_ip": "192.0.2.7", "entry_port": 443}]}
    """

    private static let versionOne = """
    {"version": 1, "kind": "windscribe.hydra.profile", "hydra_id": "b",
     "fronts": [{"exit_hostname": "ca-057.example", "exit_ip": "198.51.100.11", "exit_port": 443,
                 "entry_ip": "192.0.2.7", "entry_port": 443}]}
    """
}

/// A live connection follows the profile: onto a front when an import maps its location, off it when Remove unmaps it.
final class HydraReconnectorTests: XCTestCase {
    private let toronto = HydraProfile(fronts: [HydraFront(datacenter: "yyz-12-wg.example.com", datacenterId: 101,
                                                           entryIp: "203.0.113.5", entryPort: "8443")])
    private let london = HydraProfile(fronts: [HydraFront(datacenter: "lhr-3-wg.example.com", datacenterId: 201,
                                                          entryIp: "203.0.113.5", entryPort: "8444")])

    func testImportMappingTheConnectedLocationReconnects() async {
        let fixture = Fixture()
        await fixture.sut.profileChanged(from: nil, to: toronto)
        XCTAssertTrue(fixture.protocolManager.refreshProtocolsForLocationChangeCalled)
    }

    func testRemoveWhileConnectedThroughTheFrontReconnects() async {
        let fixture = Fixture()
        await fixture.sut.profileChanged(from: toronto, to: nil)
        XCTAssertTrue(fixture.protocolManager.refreshProtocolsForLocationChangeCalled)
    }

    func testAChangeThatLeavesTheConnectedLocationAloneDoesNothing() async {
        let fixture = Fixture()
        await fixture.sut.profileChanged(from: nil, to: london)
        await fixture.sut.profileChanged(from: toronto, to: toronto)
        XCTAssertFalse(fixture.protocolManager.refreshProtocolsCalled)
    }

    func testNothingHappensWhenDisconnectedOrOnAStaticIP() async {
        let disconnected = Fixture(status: .disconnected)
        await disconnected.sut.profileChanged(from: nil, to: toronto)
        XCTAssertFalse(disconnected.protocolManager.refreshProtocolsCalled)

        let staticIP = Fixture(targetType: .staticIP)
        await staticIP.sut.profileChanged(from: nil, to: toronto)
        XCTAssertFalse(staticIP.protocolManager.refreshProtocolsCalled)
    }

    private final class Fixture {
        let protocolManager = MockProtocolManager()
        let sut: HydraReconnector

        init(status: NEVPNStatus = .connected, targetType: ConnectionTargetType = .server) {
            let locationsManager = MockLocationsManager()
            let datacenter = DatacenterModel(id: 101, city: "Toronto", nick: "The 6", iata: "YYZ", status: 1, gps: "", tz: "",
                                             p2p: 1, isPremium: 0, wgPubkey: "test-wg-key", wgEndpoint: "yyz-12-wg.example.com",
                                             ovpnX509: "", linkSpeed: 1000)
            let location = LocationModel(id: 1, name: "Canada", countryCode: "CA", shortName: "CA", sortOrder: 1,
                                         continent: "North America", datacenters: [datacenter])
            locationsManager.mockLocation = (location, datacenter)
            locationsManager.mockConnectionTargetType = targetType
            locationsManager.lastSavedLocationId = "101"
            let vpnStateRepository = MockVPNStateRepository()
            vpnStateRepository.mockStatus = status
            sut = HydraReconnector(locationsManager: locationsManager,
                                         vpnStateRepository: vpnStateRepository,
                                         protocolManager: protocolManager,
                                         logger: MockLogger())
        }
    }
}
