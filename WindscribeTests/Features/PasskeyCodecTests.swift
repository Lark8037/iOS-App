//
//  PasskeyCodecTests.swift
//  WindscribeTests
//
//  Created by Codescribe on 2026-11-24.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import Testing
@testable import Windscribe

@Suite("Passkey codec")
struct PasskeyCodecTests {

    // MARK: - base64url

    @Test("base64url encodes without padding and with the URL-safe alphabet")
    func base64URLEncoding() {
        #expect(Data([0xfb, 0xff]).base64URLEncodedString() == "-_8")
        #expect(Data([0xfb, 0xff, 0xfe]).base64URLEncodedString() == "-__-")
        #expect(Data([0x00]).base64URLEncodedString() == "AA")
        #expect(Data().base64URLEncodedString() == "")
    }

    @Test("base64url decodes with or without padding", arguments: ["-_8", "-_8="])
    func base64URLDecoding(encoded: String) {
        #expect(Data(base64URLEncoded: encoded) == Data([0xfb, 0xff]))
    }

    @Test("base64url rejects characters outside the alphabet")
    func base64URLRejectsInvalidInput() {
        #expect(Data(base64URLEncoded: "not base64!") == nil)
    }

    @Test("base64url round-trips every length up to a block boundary", arguments: 0...9)
    func base64URLRoundTrip(length: Int) {
        let data = Data((0..<length).map { UInt8(truncatingIfNeeded: 250 + $0) })
        #expect(Data(base64URLEncoded: data.base64URLEncodedString()) == data)
    }

    // MARK: - Options → request parameters

    @Test("Registration options from the API become the platform request parameters")
    func registrationRequestFromOptions() throws {
        let response = try JSONDecoder().decode(PasskeyRegisterOptions.self, from: Data(Self.registerOptionsJSON.utf8))

        let request = try PasskeyCodec.registrationRequest(from: response.options)

        #expect(response.challengeId == "c0ffee")
        #expect(response.username == "wind_user")
        #expect(request.relyingPartyIdentifier == "windscribe.com")
        #expect(request.challenge == Data([0xfb, 0xff, 0xfe]))
        #expect(request.userName == "wind_user")
        #expect(request.userID == Data([0x01, 0x02, 0x03, 0x04]))
        #expect(request.excludedCredentialIDs == [Data([0xfb, 0xff])])
    }

    @Test("Registration options without excludeCredentials exclude nothing")
    func registrationRequestWithoutExcludedCredentials() throws {
        let json = Self.registerOptionsJSON.replacingOccurrences(
            of: #""excludeCredentials":[{"type":"public-key","id":"-_8"}]"#,
            with: #""excludeCredentials":[]"#
        )
        let response = try JSONDecoder().decode(PasskeyRegisterOptions.self, from: Data(json.utf8))

        #expect(try PasskeyCodec.registrationRequest(from: response.options).excludedCredentialIDs.isEmpty)
    }

    @Test("Login options from the API become the platform request parameters")
    func assertionRequestFromOptions() throws {
        let response = try JSONDecoder().decode(PasskeyLoginOptions.self, from: Data(Self.loginOptionsJSON.utf8))

        let request = try PasskeyCodec.assertionRequest(from: response.options)

        #expect(response.challengeId == "decaf")
        #expect(request.relyingPartyIdentifier == "windscribe.com")
        #expect(request.challenge == Data([0xfb, 0xff, 0xfe]))
        #expect(request.allowedCredentialIDs.isEmpty)
    }

    @Test("A challenge that is not base64url is refused")
    func invalidChallengeIsRefused() throws {
        let json = Self.loginOptionsJSON.replacingOccurrences(of: #""challenge":"-__-""#, with: #""challenge":"***""#)
        let response = try JSONDecoder().decode(PasskeyLoginOptions.self, from: Data(json.utf8))

        #expect(throws: PasskeyError.invalidOptions) {
            try PasskeyCodec.assertionRequest(from: response.options)
        }
    }

    @Test("An empty challenge or user handle is refused")
    func emptyValuesAreRefused() throws {
        let emptyChallenge = Self.registerOptionsJSON.replacingOccurrences(of: #""challenge":"-__-""#, with: #""challenge":"""#)
        let emptyUser = Self.registerOptionsJSON.replacingOccurrences(of: #""id":"AQIDBA""#, with: #""id":"""#)

        for json in [emptyChallenge, emptyUser] {
            let response = try JSONDecoder().decode(PasskeyRegisterOptions.self, from: Data(json.utf8))
            #expect(throws: PasskeyError.invalidOptions) {
                try PasskeyCodec.registrationRequest(from: response.options)
            }
        }
    }

    @Test("An API error is not mistaken for options")
    func errorResponseDoesNotDecode() {
        let json = #"{"errorCode":707,"errorMessage":"Rate limited"}"#

        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(PasskeyLoginOptions.self, from: Data(json.utf8))
        }
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(PasskeyRegisterOptions.self, from: Data(json.utf8))
        }
    }

    // MARK: - Credential → JSON

    @Test("A registration credential is encoded with exactly the keys the API verifies")
    func registrationCredentialJSON() throws {
        let json = PasskeyCodec.registrationCredentialJSON(
            credentialID: Data([0xfb, 0xff]),
            rawClientDataJSON: Data([0xfb, 0xff, 0xfe]),
            rawAttestationObject: Data([0x00])
        )

        let credential = try Self.object(json)
        #expect(Set(credential.keys) == ["id", "rawId", "type", "response"])
        #expect(credential["id"] as? String == "-_8")
        #expect(credential["rawId"] as? String == "-_8")
        #expect(credential["type"] as? String == "public-key")
        #expect(credential["response"] as? [String: String] == [
            "clientDataJSON": "-__-",
            "attestationObject": "AA"
        ])
    }

    @Test("An assertion credential is encoded with exactly the keys the API verifies, userHandle included")
    func assertionCredentialJSON() throws {
        let json = PasskeyCodec.assertionCredentialJSON(
            credentialID: Data([0xfb, 0xff]),
            rawClientDataJSON: Data([0xfb, 0xff, 0xfe]),
            rawAuthenticatorData: Data([0x00]),
            signature: Data([0x01, 0x02, 0x03, 0x04]),
            userID: Data([0xff, 0xff])
        )

        let credential = try Self.object(json)
        #expect(Set(credential.keys) == ["id", "rawId", "type", "response"])
        #expect(credential["id"] as? String == "-_8")
        #expect(credential["rawId"] as? String == "-_8")
        #expect(credential["type"] as? String == "public-key")
        #expect(credential["response"] as? [String: String] == [
            "clientDataJSON": "-__-",
            "authenticatorData": "AA",
            "signature": "AQIDBA",
            "userHandle": "__8"
        ])
    }

    @Test("Credential JSON carries no padding or characters outside base64url")
    func credentialJSONIsUnpaddedBase64URL() {
        let bytes = Data((0...255).map { UInt8($0) })
        let json = PasskeyCodec.assertionCredentialJSON(
            credentialID: bytes,
            rawClientDataJSON: bytes,
            rawAuthenticatorData: bytes,
            signature: bytes,
            userID: bytes
        )

        #expect(!json.contains("="))
        #expect(!json.contains("+"))
        #expect(!json.contains("/"))
    }

    // MARK: - Account responses

    @Test("The passkey list decodes, including a passkey that has never signed in")
    func passkeyListDecodes() throws {
        let json = """
        {"data":{"passkeys":[
            {"id":7,"name":"iPhone","created_at":1795000000,"last_used_at":1795000500},
            {"id":8,"name":null,"created_at":1795000100,"last_used_at":null}
        ],"passwordless":1}}
        """

        let list = try JSONDecoder().decode(PasskeyList.self, from: Data(json.utf8))

        #expect(list.passwordless)
        #expect(list.hashedAccount == nil)
        #expect(list.passkeys == [
            Passkey(id: 7, name: "iPhone", createdAt: 1_795_000_000, lastUsedAt: 1_795_000_500),
            Passkey(id: 8, name: nil, createdAt: 1_795_000_100, lastUsedAt: nil)
        ])
    }

    @Test("The passkey list tells a hashed account from an anonymous passkey account", arguments: [(1, 0, true), (0, 1, false)])
    func passkeyListDecodesHashedAccount(hashed: Int, passwordless: Int, expected: Bool) throws {
        let json = #"{"data":{"passkeys":[],"passwordless":\#(passwordless),"hashed_account":\#(hashed)}}"#

        let list = try JSONDecoder().decode(PasskeyList.self, from: Data(json.utf8))

        #expect(list.hashedAccount == expected)
        #expect(list.passwordless == !expected)
    }

    @Test("The reauth token decodes")
    func reauthTokenDecodes() throws {
        let json = #"{"data":{"reauth_token":"abc123"}}"#

        #expect(try JSONDecoder().decode(PasskeyReauthToken.self, from: Data(json.utf8)).token == "abc123")
    }

    // MARK: - Fixtures (the shapes of the API contract)

    static let registerOptionsJSON = """
    {"data":{"challenge_id":"c0ffee","username":"wind_user","options":{\
    "rp":{"id":"windscribe.com","name":"Windscribe"},\
    "user":{"id":"AQIDBA","name":"wind_user","displayName":"wind_user"},\
    "challenge":"-__-",\
    "pubKeyCredParams":[{"type":"public-key","alg":-7},{"type":"public-key","alg":-257}],\
    "timeout":300000,"attestation":"none",\
    "authenticatorSelection":{"residentKey":"required","requireResidentKey":true,"userVerification":"required"},\
    "excludeCredentials":[{"type":"public-key","id":"-_8"}]}}}
    """

    static let loginOptionsJSON = """
    {"data":{"challenge_id":"decaf","options":{\
    "challenge":"-__-","rpId":"windscribe.com","timeout":300000,\
    "userVerification":"required","allowCredentials":[]}}}
    """

    private static func object(_ json: String) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }
}
