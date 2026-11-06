//
//  HydraProfileTests.swift
//  WindscribeTests
//
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import XCTest
@testable import Windscribe

final class HydraProfileTests: XCTestCase {

    // MARK: - Parsing

    func testParsesValidProfile() throws {
        let profile = try HydraProfileFile.parse(json(Self.validProfile))

        XCTAssertEqual(profile.version, 2)
        XCTAssertEqual(profile.kind, "windscribe.hydra.profile")
        XCTAssertEqual(profile.hydraId, "my-server")
        XCTAssertEqual(profile.createdAt, "2026-10-28T19:00:00Z")
        XCTAssertEqual(profile.fronts, [
            HydraProfileFile.Front(location: "Toronto · The 6",
                       datacenter: "yyz-12-wg.example.com",
                       datacenterId: 12,
                       exitPort: 443,
                       entryIp: "203.0.113.5",
                       entryPort: 443,
                       proto: "wireguard")
        ])
    }

    func testOptionalFieldsDefault() throws {
        let profile = try HydraProfileFile.parse(json("""
        {"version": 2, "kind": "windscribe.hydra.profile",
         "fronts": [{"datacenter": "yyz-12-wg.example.com", "datacenter_id": 12, "exit_port": 443,
                     "entry_ip": "203.0.113.5", "entry_port": 443}]}
        """))

        XCTAssertEqual(profile.hydraId, "")
        XCTAssertEqual(profile.createdAt, "")
        XCTAssertFalse(profile.all)
        XCTAssertEqual(profile.fronts.first?.location, "")
        XCTAssertEqual(profile.fronts.first?.proto, "wireguard")
        XCTAssertEqual(profile.profile.fronts.first?.displayLocation, "yyz-12-wg.example.com")
    }

    func testImportedProfileKeepsWhatTheAppUses() throws {
        let profile = try HydraProfileFile.parse(json(Self.validProfile)).profile

        XCTAssertEqual(profile, HydraProfile(hydraId: "my-server", fronts: [
            HydraFront(location: "Toronto · The 6", datacenter: "yyz-12-wg.example.com", datacenterId: 12,
                       entryIp: "203.0.113.5", entryPort: "443")
        ]))
    }

    func testSavedProfileDecodesBack() {
        for all in [false, true] {
            let profile = HydraProfile(hydraId: "h", all: all,
                                       fronts: [front(entryIp: "203.0.113.5", entryPort: "443", datacenter: "yyz-12-wg.example.com")])

            XCTAssertEqual(HydraProfile.saved(profile.savedJSON), profile)
        }
    }

    func testASavedProfileTheAppCannotDecodeIsNotUsed() {
        // A later app that can't decode what an earlier one saved treats it as no profile at all.
        XCTAssertNil(HydraProfile.saved("not json"))
        XCTAssertNil(HydraProfile.saved(#"{"hydraId": "h", "fronts": [{"datacenter": "a.example"}]}"#))
        // Nor is a profile file saved as is: only what the app made from it.
        XCTAssertNil(HydraProfile.saved(Self.validProfile))
        XCTAssertNil(HydraProfile.saved(nil))
    }

    // MARK: - all

    func testAllIsFalseWhenAbsent() throws {
        XCTAssertFalse(try HydraProfileFile.parse(json(Self.validProfile)).all)
    }

    func testParsesAll() throws {
        for value in [true, false] {
            let raw = Self.validProfile.replacingOccurrences(of: "\"version\": 2,", with: "\"version\": 2, \"all\": \(value),")

            let profile = try HydraProfileFile.parse(json(raw))

            XCTAssertEqual(profile.all, value)
            XCTAssertEqual(profile.version, 2)
            XCTAssertEqual(profile.fronts.count, 1)
        }
    }

    func testRejectsANonBooleanAll() {
        for value in ["1", "0", "\"true\"", "null", "[]", "{}"] {
            let raw = Self.validProfile.replacingOccurrences(of: "\"version\": 2,", with: "\"version\": 2, \"all\": \(value),")

            assertRejects(raw, .invalidField("all", "a boolean"), message: "all must be a boolean")
        }
    }

    func testAllDoesNotAdmitOtherUnknownFields() {
        let withAll = Self.validProfile.replacingOccurrences(of: "\"version\": 2,", with: "\"version\": 2, \"all\": true,")

        assertRejects(withAll.replacingOccurrences(of: "\"all\": true,", with: "\"all\": true, \"comment\": \"hi\","),
                      .unknownField("comment"), message: "unknown field comment")
        assertRejects(Self.validProfile.replacingOccurrences(of: "\"version\": 2,", with: "\"version\": 2, \"All\": true,"),
                      .unknownField("All"))
        // all belongs to the profile, not to a front.
        assertRejects(withAll.replacingOccurrences(of: "\"protocol\": \"wireguard\"", with: "\"protocol\": \"wireguard\", \"all\": true"),
                      .front(1, .unknownField("all")), message: "front 1: unknown field all")
        assertRejects(withAll.replacingOccurrences(of: "\"version\": 2", with: "\"version\": 3"), .unsupportedVersion(3))
    }

    func testRejectsAVersion1ProfileWithItsOwnMessage() {
        let versionOne = """
        {"version": 1, "kind": "windscribe.hydra.profile", "hydra_id": "my-server",
         "fronts": [{"location": "Toronto", "exit_hostname": "ca-056.example", "exit_ip": "198.51.100.10",
                     "exit_port": 443, "entry_ip": "203.0.113.5", "entry_port": 443, "protocol": "wireguard"}]}
        """

        assertRejects(versionOne, .serverFrontVersion,
                      message: "This hydra profile is from an older hydra and names one server; ask for a new one")
        let fileFront = HydraProfileFile.Front(datacenter: "a.example", datacenterId: 12, exitPort: 443, entryIp: "203.0.113.5", entryPort: 443)
        XCTAssertThrowsError(try HydraProfileFile(version: 1, fronts: [fileFront]).validate()) { error in
            XCTAssertEqual(error as? HydraProfileError, .serverFrontVersion)
        }
    }

    func testRejectsVersion1FieldsInAVersion2Front() {
        for field in ["\"exit_ip\": \"198.51.100.10\"", "\"exit_hostname\": \"ca-056.example\""] {
            let raw = Self.validProfile.replacingOccurrences(of: "\"exit_port\": 443,", with: "\"exit_port\": 443, \(field),")
            let name = String(field.dropFirst().prefix { $0 != "\"" })

            assertRejects(raw, .front(1, .unknownField(name)), message: "front 1: unknown field \(name)")
        }
    }

    func testRejectsAVersion2FrontWithoutADatacenter() {
        let raw = Self.validProfile.replacingOccurrences(of: "\"datacenter\": \"yyz-12-wg.example.com\",", with: "")

        assertRejects(raw, .front(1, .missingField("datacenter")), message: "front 1: datacenter is required")
    }

    func testRejectsUnknownTopLevelKey() {
        let raw = Self.validProfile.replacingOccurrences(of: "\"version\": 2,", with: "\"version\": 2, \"comment\": \"hi\",")

        assertRejects(raw, .unknownField("comment"), message: "unknown field comment")
    }

    func testRejectsPrivateKeyInFront() {
        let raw = Self.validProfile.replacingOccurrences(of: "\"protocol\": \"wireguard\"",
                                                         with: "\"protocol\": \"wireguard\", \"PrivateKey\": \"x\"")

        assertRejects(raw, .front(1, .unknownField("PrivateKey")), message: "front 1: unknown field PrivateKey")
    }

    func testRejectsIPv6EntryAddress() {
        assertRejects(Self.validProfile.replacingOccurrences(of: "203.0.113.5", with: "2001:db8::5"),
                      .front(1, .invalidField("entry_ip", "a dotted IPv4 address")),
                      message: "front 1: entry_ip must be a dotted IPv4 address")
    }

    func testRejectsHostnamesAndMalformedIPv4() {
        for value in ["", "entry.example", "203.0.113", "203.0.113.5.1", "203.0.113.256", "203.0.113.05", " 203.0.113.5", "203.0.113.-5"] {
            let raw = Self.validProfile.replacingOccurrences(of: "203.0.113.5", with: value)
            assertRejects(raw, .front(1, .invalidField("entry_ip", "a dotted IPv4 address")))
        }
    }

    func testDatacenterMustBeAHostname() {
        XCTAssertTrue(HydraProfileFile.Front.isHostname("yyz-12-wg.windscribe.com"))
        XCTAssertTrue(HydraProfileFile.Front.isHostname("locl-1-wg.dev.test"))
        XCTAssertTrue(HydraProfileFile.Front.isHostname(String(repeating: "a", count: 63) + ".example"))
        let longest = [String](repeating: String(repeating: "a", count: 63), count: 3).joined(separator: ".") + "." + String(repeating: "b", count: 61)
        XCTAssertEqual(longest.utf8.count, 253)
        XCTAssertTrue(HydraProfileFile.Front.isHostname(longest))

        for bad in ["", "localhost", "a..b", "-a.example", "a-.example", "a b.example", "a_b.example", ".example", "example.",
                    " yyz-12-wg.example.com", "yyz-12-wg.example.com:443", "198.51.100.10:443", "tést.example",
                    String(repeating: "a", count: 64) + ".example", longest + "a"] {
            XCTAssertFalse(HydraProfileFile.Front.isHostname(bad), bad)
            let raw = Self.validProfile.replacingOccurrences(of: "yyz-12-wg.example.com", with: bad)
            assertRejects(raw, .front(1, .invalidField("datacenter", "a hostname")), message: "front 1: datacenter must be a hostname")
        }
    }

    func testDatacenterIdIsAPositiveWholeNumber() throws {
        let largest = Self.validProfile.replacingOccurrences(of: "\"datacenter_id\": 12", with: "\"datacenter_id\": 2147483647")
        XCTAssertEqual(try HydraProfileFile.parse(json(largest)).fronts.first?.datacenterId, 2147483647)
        for value in ["0", "-1", "12.5", "2147483648", "\"12\"", "true", "null"] {
            let raw = Self.validProfile.replacingOccurrences(of: "\"datacenter_id\": 12", with: "\"datacenter_id\": \(value)")
            assertRejects(raw, .front(1, .invalidField("datacenter_id", "a positive whole number")),
                          message: "front 1: datacenter_id must be a positive whole number")
        }
        let missing = Self.validProfile.replacingOccurrences(of: "\"datacenter_id\": 12,", with: "")
        assertRejects(missing, .front(1, .missingField("datacenter_id")))
    }

    func testRejectsBadPorts() {
        for value in ["0", "65536", "-1", "\"443\"", "443.5", "true"] {
            let raw = Self.validProfile.replacingOccurrences(of: "\"entry_port\": 443", with: "\"entry_port\": \(value)")
            assertRejects(raw, .front(1, .invalidField("entry_port", "1-65535")), message: "front 1: entry_port must be 1-65535")
        }
        let raw = Self.validProfile.replacingOccurrences(of: "\"exit_port\": 443", with: "\"exit_port\": 0")
        assertRejects(raw, .front(1, .invalidField("exit_port", "1-65535")))
    }

    func testAcceptsPortBounds() throws {
        let raw = Self.validProfile
            .replacingOccurrences(of: "\"entry_port\": 443", with: "\"entry_port\": 65535")
            .replacingOccurrences(of: "\"exit_port\": 443", with: "\"exit_port\": 1")

        let profile = try HydraProfileFile.parse(json(raw))

        XCTAssertEqual(profile.fronts.first?.entryPort, 65535)
        XCTAssertEqual(profile.fronts.first?.exitPort, 1)
    }

    func testRejectsWrongKind() {
        let raw = Self.validProfile.replacingOccurrences(of: "windscribe.hydra.profile", with: "windscribe.other")

        assertRejects(raw, .unsupportedKind("windscribe.other"))
    }

    func testRejectsOtherVersions() {
        for version in [0, 3] {
            let raw = Self.validProfile.replacingOccurrences(of: "\"version\": 2", with: "\"version\": \(version)")

            assertRejects(raw, .unsupportedVersion(version), message: "unsupported profile version \(version)")
        }
    }

    func testRejectsEmptyFronts() {
        assertRejects("""
        {"version": 2, "kind": "windscribe.hydra.profile", "fronts": []}
        """, .noFronts, message: "profile has no fronts")
    }

    func testRejectsMissingFronts() {
        assertRejects("""
        {"version": 2, "kind": "windscribe.hydra.profile"}
        """, .missingField("fronts"))
    }

    func testRejectsDuplicateEntry() {
        let raw = """
        {"version": 2, "kind": "windscribe.hydra.profile", "fronts": [
          {"datacenter": "yyz-12-wg.example.com", "datacenter_id": 12, "exit_port": 443, "entry_ip": "203.0.113.5", "entry_port": 443},
          {"datacenter": "lhr-3-wg.example.com", "datacenter_id": 3, "exit_port": 443, "entry_ip": "203.0.113.5", "entry_port": 443}
        ]}
        """

        assertRejects(raw, .front(2, .duplicateEntry("203.0.113.5:443", "yyz-12-wg.example.com")),
                      message: "front 2: entry 203.0.113.5:443 already maps to yyz-12-wg.example.com")
    }

    func testAcceptsSameEntryIPOnDifferentPorts() throws {
        let raw = """
        {"version": 2, "kind": "windscribe.hydra.profile", "fronts": [
          {"datacenter": "yyz-12-wg.example.com", "datacenter_id": 12, "exit_port": 443, "entry_ip": "203.0.113.5", "entry_port": 443},
          {"datacenter": "lhr-3-wg.example.com", "datacenter_id": 3, "exit_port": 443, "entry_ip": "203.0.113.5", "entry_port": 444}
        ]}
        """

        XCTAssertEqual(try HydraProfileFile.parse(json(raw)).fronts.count, 2)
    }

    func testRejectsNonWireGuardProtocol() {
        let raw = Self.validProfile.replacingOccurrences(of: "\"protocol\": \"wireguard\"", with: "\"protocol\": \"openvpn\"")

        assertRejects(raw, .front(1, .unsupportedProtocol("openvpn")))
    }

    func testRejectsMissingEntryIP() {
        let raw = Self.validProfile.replacingOccurrences(of: "\"entry_ip\": \"203.0.113.5\",", with: "")

        assertRejects(raw, .front(1, .missingField("entry_ip")))
    }

    func testRejectsNullOptionalField() {
        let raw = Self.validProfile.replacingOccurrences(of: "\"my-server\"", with: "null")

        assertRejects(raw, .invalidField("hydra_id", "a string"))
    }

    func testRejectsNonJSONAndNonObjects() {
        assertRejects("not json", .notJSON)
        assertRejects("[]", .notAnObject)
        assertRejects("""
        {"version": 2, "kind": "windscribe.hydra.profile", "fronts": ["203.0.113.5:443"]}
        """, .front(1, .notAnObject))
    }

    func testRejectsFilesOver64KiB() throws {
        let padding = String(repeating: " ", count: HydraProfileFile.maxFileSize)
        let data = json(Self.validProfile + padding)

        XCTAssertGreaterThan(data.count, HydraProfileFile.maxFileSize)
        XCTAssertThrowsError(try HydraProfileFile.parse(data)) { error in
            XCTAssertEqual(error as? HydraProfileError, .tooLarge)
        }
    }

    // MARK: - Matching

    func testMatchesTheDatacenterById() throws {
        let profile = try HydraProfileFile.parse(json(Self.validProfile)).profile

        XCTAssertEqual(profile.front(forDatacenter: 12)?.entryEndpoint, "203.0.113.5:443")
        XCTAssertNil(profile.front(forDatacenter: 13))
        // A location with no datacenter, as the tunnel extension reads an unsaved id.
        XCTAssertNil(profile.front(forDatacenter: 0))
    }

    func testMatchesTheIdNotTheHostname() {
        // A front naming this datacenter's hostname with another datacenter's id is that other datacenter's front.
        let profile = HydraProfile(fronts: [front(entryIp: "203.0.113.5", entryPort: "443", datacenter: "yyz-12-wg.example.com",
                                                  datacenterId: 3)])

        XCTAssertNil(profile.front(forDatacenter: 12))
        XCTAssertNotNil(profile.front(forDatacenter: 3))
    }

    func testPicksTheFrontForEachDatacenter() {
        let profile = HydraProfile(fronts: [
            front(entryIp: "203.0.113.5", entryPort: "443", datacenter: "yyz-12-wg.example.com", datacenterId: 12),
            front(entryIp: "203.0.113.5", entryPort: "444", datacenter: "lhr-3-wg.example.com", datacenterId: 3)
        ])

        XCTAssertEqual(profile.front(forDatacenter: 12)?.entryPort, "443")
        XCTAssertEqual(profile.front(forDatacenter: 3)?.entryPort, "444")
    }

    // MARK: - Endpoint swap

    func testFrontedDatacenterUsesTheHydraEntry() {
        let hydraFront = front(entryIp: "203.0.113.5", entryPort: "8443", datacenter: "yyz-12-wg.example.com")

        let endpoint = HydraPeerEndpoint(front: hydraFront, nodeAddress: "198.51.100.10", port: "443")

        XCTAssertEqual(endpoint.address, "203.0.113.5")
        XCTAssertEqual(endpoint.port, "8443")
        XCTAssertEqual(endpoint.front?.datacenter, "yyz-12-wg.example.com")
    }

    func testUnfrontedNodeKeepsItsAddressAndPort() {
        let endpoint = HydraPeerEndpoint(front: nil, nodeAddress: "198.51.100.11", port: "443")

        XCTAssertEqual(endpoint, HydraPeerEndpoint(address: "198.51.100.11", port: "443", front: nil))
    }

    func testReportsTheRequestedPortForTheSavedHydraEntry() {
        XCTAssertEqual(HydraProfile.reportedPort(address: "203.0.113.5", port: "8443", requestedPort: "443",
                                                 savedAddress: "203.0.113.5", savedPort: "8443"), "443")
    }

    func testReportsTheRequestedPortAfterTheProfileIsRemoved() {
        // The tunnel still dials the entry until the next connect; it must not report the entry port.
        XCTAssertEqual(HydraProfile.reportedPort(address: "203.0.113.5", port: "8443", requestedPort: "443",
                                                 savedAddress: "203.0.113.5", savedPort: "8443"), "443")
    }

    func testReportsTheTunnelPortOtherwise() {
        XCTAssertEqual(HydraProfile.reportedPort(address: "198.51.100.10", port: "443", requestedPort: "443",
                                                 savedAddress: "203.0.113.5", savedPort: "8443"), "443")
        XCTAssertEqual(HydraProfile.reportedPort(address: "203.0.113.5", port: "443", requestedPort: "80",
                                                 savedAddress: "203.0.113.5", savedPort: "8443"), "443")
        XCTAssertEqual(HydraProfile.reportedPort(address: "198.51.100.10", port: "8443", requestedPort: nil,
                                                 savedAddress: "198.51.100.10", savedPort: "8443"), "8443")
    }

    func testRedactsTheEntryAddressForLogs() {
        let hydraFront = front(entryIp: "203.0.113.5", entryPort: "8443", datacenter: "yyz-12-wg.example.com")

        XCTAssertEqual(hydraFront.redactedEntryEndpoint, "203.0.113.***:8443")
    }


    // MARK: - Tunnel extension (always-on restarts without the app)

    func testExtensionRedirectsCredentialsSavedForTheFrontedDatacenter() {
        // Whichever server the app saved, the datacenter it belongs to decides.
        for server in ["198.51.100.55", "198.51.100.56"] {
            let front = HydraProfile.frontForSavedTunnel(profile: Self.parsedProfile,
                                                         isCustomConfig: false,
                                                         savedDatacenterId: 12,
                                                         savedEndpoint: server,
                                                         savedPort: "443")

            XCTAssertEqual(front?.entryEndpoint, "203.0.113.5:443", server)
            XCTAssertEqual(front?.datacenter, "yyz-12-wg.example.com")
        }
    }

    func testExtensionLeavesCredentialsThatAlreadyDialTheEntry() {
        XCTAssertNil(HydraProfile.frontForSavedTunnel(profile: Self.parsedProfile,
                                                      isCustomConfig: false,
                                                      savedDatacenterId: 12,
                                                      savedEndpoint: "203.0.113.5",
                                                      savedPort: "443"))
        // The same entry address on the app's port still moves to the entry's port.
        XCTAssertEqual(HydraProfile.frontForSavedTunnel(profile: Self.parsedProfile,
                                                        isCustomConfig: false,
                                                        savedDatacenterId: 12,
                                                        savedEndpoint: "203.0.113.5",
                                                        savedPort: "80")?.entryPort, "443")
    }

    func testExtensionNeverRedirectsAStaticIPOrAnotherDatacenter() {
        // A static IP saves no datacenter, even when its server's hostname or address is one a front's datacenter has.
        XCTAssertNil(HydraProfile.frontForSavedTunnel(profile: Self.parsedProfile,
                                                      isCustomConfig: false,
                                                      savedDatacenterId: nil,
                                                      savedEndpoint: "198.51.100.56",
                                                      savedPort: "443"))
        XCTAssertNil(HydraProfile.frontForSavedTunnel(profile: Self.parsedProfile,
                                                      isCustomConfig: false,
                                                      savedDatacenterId: 3,
                                                      savedEndpoint: "198.51.100.56",
                                                      savedPort: "443"))
    }

    func testExtensionIgnoresCustomConfigsAndMissingOrInvalidProfiles() {
        XCTAssertNil(HydraProfile.frontForSavedTunnel(profile: Self.parsedProfile,
                                                      isCustomConfig: true,
                                                      savedDatacenterId: 12,
                                                      savedEndpoint: "198.51.100.56",
                                                      savedPort: "443"))
        XCTAssertNil(HydraProfile.frontForSavedTunnel(profile: nil,
                                                      isCustomConfig: false,
                                                      savedDatacenterId: 12,
                                                      savedEndpoint: "198.51.100.56",
                                                      savedPort: "443"))
        // A saved profile the app can't decode reaches the extension as no profile.
        XCTAssertNil(HydraProfile.frontForSavedTunnel(profile: HydraProfile.saved("not json"),
                                                      isCustomConfig: false,
                                                      savedDatacenterId: 12,
                                                      savedEndpoint: "198.51.100.56",
                                                      savedPort: "443"))
    }

    // MARK: - Helpers

    private static let validProfile = """
    {
      "version": 2,
      "kind": "windscribe.hydra.profile",
      "hydra_id": "my-server",
      "created_at": "2026-10-28T19:00:00Z",
      "fronts": [
        {
          "location": "Toronto · The 6",
          "datacenter": "yyz-12-wg.example.com",
          "datacenter_id": 12,
          "exit_port": 443,
          "entry_ip": "203.0.113.5",
          "entry_port": 443,
          "protocol": "wireguard"
        }
      ]
    }
    """

    // swiftlint:disable:next force_try
    private static let parsedProfile = try! HydraProfileFile.parse(Data(validProfile.utf8)).profile

    private func json(_ raw: String) -> Data {
        Data(raw.utf8)
    }

    private func front(entryIp: String, entryPort: String, datacenter: String, datacenterId: Int = 12) -> HydraFront {
        HydraFront(location: "Toronto",
                   datacenter: datacenter,
                   datacenterId: datacenterId,
                   entryIp: entryIp,
                   entryPort: entryPort)
    }

    private func assertRejects(_ raw: String,
                               _ expected: HydraProfileError,
                               message: String? = nil,
                               file: StaticString = #filePath,
                               line: UInt = #line) {
        XCTAssertThrowsError(try HydraProfileFile.parse(json(raw)), file: file, line: line) { error in
            XCTAssertEqual(error as? HydraProfileError, expected, file: file, line: line)
            if let message {
                XCTAssertEqual((error as? HydraProfileError)?.description, message, file: file, line: line)
            }
        }
    }
}
