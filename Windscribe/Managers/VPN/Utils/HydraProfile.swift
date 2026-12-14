//
//  HydraProfile.swift
//  Windscribe
//
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation

/// The imported hydra profile, as the app saves and uses it.
///
/// hydra fronts a Windscribe datacenter with a private UDP entry and forwards each connection to one of the
/// datacenter's servers, so a front names the datacenter, never a server: by its WireGuard hostname, which hydra
/// resolves, and its id, which the app matches on.
/// The profile holds addresses only: keys, AmneziaWG parameters and `WgConfigs/init` stay in the app's normal session.
///
/// It is only ever made from a `HydraProfileFile` that passed validation at import, and saved with its own automatic
/// `Codable`. A saved profile that a later app can't decode is not used anywhere: settings show no profile and
/// connections go direct, the same as before an import. Fields added later must be optional so a saved profile keeps
/// decoding.
struct HydraProfile: Codable, Equatable, Sendable {
    /// The profile's `hydra_id`; empty when it has none.
    let hydraId: String
    /// Set by hydra when the profile fronts every Windscribe datacenter. Fronts still match by id as usual; this only
    /// lets settings say so instead of listing them.
    let all: Bool
    let fronts: [HydraFront]

    init(hydraId: String = "", all: Bool = false, fronts: [HydraFront]) {
        self.hydraId = hydraId
        self.all = all
        self.fronts = fronts
    }

    /// Name shown in settings; empty when the profile has no `hydra_id`.
    var displayName: String {
        hydraId.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The front for the datacenter with this id (`DatacenterModel.id`).
    func front(forDatacenter id: Int) -> HydraFront? {
        fronts.first { $0.matches(datacenterId: id) }
    }

    /// The WireGuard port to report for a tunnel that dials `address:port`. For a hydra entry that is the port
    /// the app asked for, so the protocol list never offers the entry port to nodes that do not listen on it.
    /// `savedAddress` and `savedPort` are the peer the app last saved, which is the entry while `requestedPort` is set,
    /// with or without a profile.
    static func reportedPort(address: String, port: String, requestedPort: String?,
                             savedAddress: String?, savedPort: String?) -> String {
        guard let requestedPort, address == savedAddress, port == savedPort else {
            return port
        }
        return requestedPort
    }

    /// The front a WireGuard tunnel started without the app (always-on, on-demand) must dial instead of the saved peer,
    /// or nil when the saved peer stays.
    ///
    /// Only the datacenter the app saved with the credentials can match, so static IPs and custom configs, which save
    /// none, are never redirected. Saved credentials that already dial the front's entry need no change.
    static func frontForSavedTunnel(profile: HydraProfile?,
                                    isCustomConfig: Bool,
                                    savedDatacenterId: Int?,
                                    savedEndpoint: String?,
                                    savedPort: String?) -> HydraFront? {
        guard !isCustomConfig,
              let profile,
              let savedDatacenterId,
              let front = profile.front(forDatacenter: savedDatacenterId),
              savedEndpoint != front.entryIp || savedPort != front.entryPort else {
            return nil
        }
        return front
    }

    // MARK: - Saving

    /// The JSON the app saves for this profile.
    var savedJSON: String? {
        guard let data = try? JSONEncoder().encode(self) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    /// A saved profile, or nil when there is none or it can't be decoded.
    static func saved(_ json: String?) -> HydraProfile? {
        guard let json else {
            return nil
        }
        return try? JSONDecoder().decode(HydraProfile.self, from: Data(json.utf8))
    }
}

/// One hydra UDP entry mapped to one Windscribe datacenter, as the app uses it. hydra forwards a connection to one of
/// the datacenter's servers.
struct HydraFront: Codable, Equatable, Sendable {
    /// Free-text label from the profile. The app names a datacenter it knows by its own name instead.
    let location: String
    /// The datacenter's WireGuard hostname, `wg_endpoint` in the server list (`yyz-12-wg.example.com`). hydra
    /// resolves it; the app only logs the hostname and matches the front on the datacenter id, which DNS changes
    /// don't move.
    let datacenter: String
    /// The datacenter's id, `id` in the server list (`DatacenterModel.id`). The app matches a front on it.
    let datacenterId: Int
    let entryIp: String
    /// A port, as a string like every other port in the app.
    let entryPort: String

    init(location: String = "", datacenter: String, datacenterId: Int, entryIp: String, entryPort: String) {
        self.location = location
        self.datacenter = datacenter
        self.datacenterId = datacenterId
        self.entryIp = entryIp
        self.entryPort = entryPort
    }

    /// `ip:port` the app uses as the WireGuard peer endpoint.
    var entryEndpoint: String {
        "\(entryIp):\(entryPort)"
    }

    /// `entryEndpoint` for logs. The entry is often also the user's own egress address.
    var redactedEntryEndpoint: String {
        "\(entryIp.redactedIP):\(entryPort)"
    }

    /// The profile's location label, or the datacenter hostname when the profile names no location.
    var displayLocation: String {
        let trimmedLocation = location.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedLocation.isEmpty ? datacenter : trimmedLocation
    }

    /// Whether this front is for the datacenter with this id. A static IP has none, so it never matches.
    func matches(datacenterId id: Int) -> Bool {
        id == datacenterId
    }
}

/// A hydra profile file (`windscribe.hydra.profile`, version 2), as hydra writes it. Only an import reads one.
///
/// Parsing and validation follow hydra's `Profile::from_json` and `validate` (`src/profile.rs`): unknown fields, a
/// version 1 profile, bad addresses and ports are refused, so a pasted key or a server address never gets in.
struct HydraProfileFile: Decodable, Equatable, Sendable {
    static let supportedKind = "windscribe.hydra.profile"
    static let supportedVersion = 2
    /// Version 1 fronted one server (`exit_hostname`, `exit_ip`).
    static let serverFrontVersion = 1
    static let maxFileSize = 64 * 1024

    let version: Int
    let kind: String
    let hydraId: String
    let createdAt: String
    let all: Bool
    let fronts: [Front]

    init(version: Int = HydraProfileFile.supportedVersion,
         kind: String = HydraProfileFile.supportedKind,
         hydraId: String = "",
         createdAt: String = "",
         all: Bool = false,
         fronts: [Front]) {
        self.version = version
        self.kind = kind
        self.hydraId = hydraId
        self.createdAt = createdAt
        self.all = all
        self.fronts = fronts
    }

    /// Decodes and validates a profile file.
    /// - Throws: `HydraProfileError` describing the first problem found.
    static func parse(_ data: Data) throws -> HydraProfileFile {
        guard data.count <= maxFileSize else {
            throw HydraProfileError.tooLarge
        }
        let file: HydraProfileFile
        do {
            file = try JSONDecoder().decode(HydraProfileFile.self, from: data)
        } catch let error as HydraProfileError {
            throw error
        } catch {
            throw HydraProfileError.notJSON
        }
        try file.validate()
        return file
    }

    /// The profile the app saves and uses.
    var profile: HydraProfile {
        HydraProfile(hydraId: hydraId, all: all, fronts: fronts.map {
            HydraFront(location: $0.location, datacenter: $0.datacenter, datacenterId: $0.datacenterId,
                       entryIp: $0.entryIp, entryPort: String($0.entryPort))
        })
    }

    func validate() throws {
        guard kind == Self.supportedKind else {
            throw HydraProfileError.unsupportedKind(kind)
        }
        guard version != Self.serverFrontVersion else {
            throw HydraProfileError.serverFrontVersion
        }
        guard version == Self.supportedVersion else {
            throw HydraProfileError.unsupportedVersion(version)
        }
        guard !fronts.isEmpty else {
            throw HydraProfileError.noFronts
        }
        var datacentersByEntry: [String: String] = [:]
        for (index, front) in fronts.enumerated() {
            do {
                try front.validate()
            } catch let error as HydraProfileError {
                throw HydraProfileError.front(index + 1, error)
            }
            let entry = "\(front.entryIp):\(front.entryPort)"
            if let other = datacentersByEntry[entry] {
                throw HydraProfileError.front(index + 1, .duplicateEntry(entry, other))
            }
            datacentersByEntry[entry] = front.datacenter
        }
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case version
        case kind
        case hydraId = "hydra_id"
        case createdAt = "created_at"
        case all
        case fronts
    }

    init(from decoder: Decoder) throws {
        // A version 1 profile names one server: say so rather than fail on its fields, as hydra does.
        if let container = try? decoder.container(keyedBy: CodingKeys.self),
           (try? container.decode(Int.self, forKey: .version)) == Self.serverFrontVersion {
            throw HydraProfileError.serverFrontVersion
        }
        // Decodable ignores unknown keys, so a pasted PrivateKey would be dropped silently. Reject it.
        try HydraJSONKey.rejectUnknownKeys(in: decoder, allowed: CodingKeys.allCases.map(\.stringValue))
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.hydraRequired(Int.self, .version, expected: "an integer")
        kind = try container.hydraRequired(String.self, .kind, expected: "a string")
        hydraId = try container.hydraOptional(String.self, .hydraId, expected: "a string") ?? ""
        createdAt = try container.hydraOptional(String.self, .createdAt, expected: "a string") ?? ""
        all = try container.hydraOptional(Bool.self, .all, expected: "a boolean") ?? false

        guard container.contains(.fronts) else {
            throw HydraProfileError.missingField(CodingKeys.fronts.stringValue)
        }
        var list: UnkeyedDecodingContainer
        do {
            list = try container.nestedUnkeyedContainer(forKey: .fronts)
        } catch {
            throw HydraProfileError.invalidField(CodingKeys.fronts.stringValue, "an array")
        }
        var fronts: [Front] = []
        while !list.isAtEnd {
            let number = fronts.count + 1
            do {
                fronts.append(try list.decode(Front.self))
            } catch let error as HydraProfileError {
                throw HydraProfileError.front(number, error)
            } catch {
                throw HydraProfileError.front(number, .notAnObject)
            }
        }
        self.fronts = fronts
    }

    /// One front as the file has it: ports are JSON numbers.
    struct Front: Decodable, Equatable, Sendable {
        static let wireGuardProtocol = "wireguard"

        let location: String
        let datacenter: String
        let datacenterId: Int
        let exitPort: Int
        let entryIp: String
        let entryPort: Int
        let proto: String

        init(location: String = "",
             datacenter: String,
             datacenterId: Int,
             exitPort: Int,
             entryIp: String,
             entryPort: Int,
             proto: String = Front.wireGuardProtocol) {
            self.location = location
            self.datacenter = datacenter
            self.datacenterId = datacenterId
            self.exitPort = exitPort
            self.entryIp = entryIp
            self.entryPort = entryPort
            self.proto = proto
        }

        func validate() throws {
            guard proto == Self.wireGuardProtocol else {
                throw HydraProfileError.unsupportedProtocol(proto)
            }
            guard Self.isHostname(datacenter) else {
                throw HydraProfileError.invalidField(CodingKeys.datacenter.stringValue, "a hostname")
            }
            guard (1...Int(Int32.max)).contains(datacenterId) else {
                throw HydraProfileError.invalidField(CodingKeys.datacenterId.stringValue, "a positive whole number")
            }
            guard Self.isPort(exitPort) else {
                throw HydraProfileError.invalidField(CodingKeys.exitPort.stringValue, "1-65535")
            }
            guard Self.isDottedIPv4(entryIp) else {
                throw HydraProfileError.invalidField(CodingKeys.entryIp.stringValue, "a dotted IPv4 address")
            }
            guard Self.isPort(entryPort) else {
                throw HydraProfileError.invalidField(CodingKeys.entryPort.stringValue, "1-65535")
            }
        }

        /// A DNS name, as hydra's `is_hostname`: dot-separated labels of ASCII letters, digits and inner hyphens,
        /// each 1-63 bytes, at most 253 bytes in all, with at least one dot.
        static func isHostname(_ name: String) -> Bool {
            let bytes = Array(name.utf8)
            guard bytes.count <= 253, bytes.contains(UInt8(ascii: ".")) else {
                return false
            }
            let hyphen = UInt8(ascii: "-")
            return bytes.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false).allSatisfy { label in
                guard (1...63).contains(label.count), label.first != hyphen, label.last != hyphen else {
                    return false
                }
                return label.allSatisfy { byte in
                    byte == hyphen
                        || (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte)
                        || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte)
                        || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
                }
            }
        }

        /// Four decimal octets 0-255 without leading zeros, as Rust's `Ipv4Addr` parses them.
        static func isDottedIPv4(_ value: String) -> Bool {
            let octets = value.split(separator: ".", omittingEmptySubsequences: false)
            guard octets.count == 4 else { return false }
            return octets.allSatisfy { octet in
                guard (1...3).contains(octet.count),
                      octet.allSatisfy({ "0123456789".contains($0) }),
                      octet.count == 1 || octet.first != "0",
                      let number = Int(octet) else {
                    return false
                }
                return number <= 255
            }
        }

        static func isPort(_ value: Int) -> Bool {
            (1...65535).contains(value)
        }

        private enum CodingKeys: String, CodingKey, CaseIterable {
            case location
            case datacenter
            case datacenterId = "datacenter_id"
            case exitPort = "exit_port"
            case entryIp = "entry_ip"
            case entryPort = "entry_port"
            case proto = "protocol"
        }

        init(from decoder: Decoder) throws {
            // A version 1 field (`exit_hostname`, `exit_ip`) or a pasted key is refused here.
            try HydraJSONKey.rejectUnknownKeys(in: decoder, allowed: CodingKeys.allCases.map(\.stringValue))
            let container = try decoder.container(keyedBy: CodingKeys.self)
            location = try container.hydraOptional(String.self, .location, expected: "a string") ?? ""
            datacenter = try container.hydraRequired(String.self, .datacenter, expected: "a hostname")
            datacenterId = try container.hydraRequired(Int.self, .datacenterId, expected: "a positive whole number")
            exitPort = try container.hydraRequired(Int.self, .exitPort, expected: "1-65535")
            entryIp = try container.hydraRequired(String.self, .entryIp, expected: "a dotted IPv4 address")
            entryPort = try container.hydraRequired(Int.self, .entryPort, expected: "1-65535")
            proto = try container.hydraOptional(String.self, .proto, expected: "a string") ?? Self.wireGuardProtocol
        }
    }
}

/// The WireGuard peer endpoint chosen for one connection attempt.
struct HydraPeerEndpoint: Equatable, Sendable {
    let address: String
    let port: String
    /// The front used, or nil when the node is dialled directly.
    let front: HydraFront?
}

extension HydraPeerEndpoint {
    /// The front's entry when the datacenter is fronted, otherwise the node's own address and the port the app chose.
    init(front: HydraFront?, nodeAddress: String, port: String) {
        if let front {
            self.init(address: front.entryIp, port: front.entryPort, front: front)
        } else {
            self.init(address: nodeAddress, port: port, front: nil)
        }
    }
}

enum HydraProfileError: Error, Equatable, CustomStringConvertible, LocalizedError {
    case tooLarge
    case notJSON
    case notAnObject
    case unknownField(String)
    case missingField(String)
    case invalidField(String, String)
    case unsupportedKind(String)
    case unsupportedVersion(Int)
    case unsupportedProtocol(String)
    case noFronts
    case duplicateEntry(String, String)
    indirect case front(Int, HydraProfileError)
    /// A version 1 profile, which fronted one server.
    case serverFrontVersion

    var description: String {
        switch self {
        case .tooLarge:
            return "profile is larger than 64 KiB"
        case .notJSON:
            return "profile is not valid JSON"
        case .notAnObject:
            return "not a JSON object"
        case let .unknownField(field):
            return "unknown field \(field)"
        case let .missingField(field):
            return "\(field) is required"
        case let .invalidField(field, expected):
            return "\(field) must be \(expected)"
        case let .unsupportedKind(kind):
            return "unsupported profile kind \"\(kind)\""
        case let .unsupportedVersion(version):
            return "unsupported profile version \(version)"
        case let .unsupportedProtocol(proto):
            return "unsupported protocol \"\(proto)\""
        case .noFronts:
            return "profile has no fronts"
        case let .duplicateEntry(endpoint, datacenter):
            return "entry \(endpoint) already maps to \(datacenter)"
        case let .front(number, error):
            return "front \(number): \(error.description)"
        case .serverFrontVersion:
            return "This hydra profile is from an older hydra and names one server; ask for a new one"
        }
    }

    var errorDescription: String? {
        description
    }
}

/// Any JSON object key, so unknown keys can be listed.
private struct HydraJSONKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }

    init(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        return nil
    }

    static func rejectUnknownKeys(in decoder: Decoder, allowed: [String]) throws {
        let container: KeyedDecodingContainer<HydraJSONKey>
        do {
            container = try decoder.container(keyedBy: HydraJSONKey.self)
        } catch {
            throw HydraProfileError.notAnObject
        }
        let unknown = container.allKeys.map(\.stringValue).filter { !allowed.contains($0) }.sorted()
        if let first = unknown.first {
            throw HydraProfileError.unknownField(first)
        }
    }
}

private extension KeyedDecodingContainer {
    func hydraRequired<T: Decodable>(_ type: T.Type, _ key: Key, expected: String) throws -> T {
        guard contains(key) else {
            throw HydraProfileError.missingField(key.stringValue)
        }
        do {
            return try decode(type, forKey: key)
        } catch {
            throw HydraProfileError.invalidField(key.stringValue, expected)
        }
    }

    /// Absent keys are nil; a present key must hold the right type (`null` included, as in hydra).
    func hydraOptional<T: Decodable>(_ type: T.Type, _ key: Key, expected: String) throws -> T? {
        guard contains(key) else {
            return nil
        }
        do {
            return try decode(type, forKey: key)
        } catch {
            throw HydraProfileError.invalidField(key.stringValue, expected)
        }
    }
}
