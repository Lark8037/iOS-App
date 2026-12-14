//
//  PasskeyAuthenticating.swift
//  Windscribe
//
//  Created by Codescribe on 2026-11-24.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation

/// Parameters of a platform passkey registration (the system "Create a passkey" sheet).
struct PasskeyRegistrationRequest: Equatable, Sendable {
    let relyingPartyIdentifier: String
    let challenge: Data
    let userName: String
    let userID: Data
    let excludedCredentialIDs: [Data]
}

/// Parameters of a platform passkey assertion (the system "Sign in" sheet).
/// An empty `allowedCredentialIDs` lets the system offer every passkey it holds for the relying party.
struct PasskeyAssertionRequest: Equatable, Sendable {
    let relyingPartyIdentifier: String
    let challenge: Data
    let allowedCredentialIDs: [Data]
}

/// How a system passkey sheet ended, when it did not fail.
enum PasskeyOutcome: Equatable, Sendable {
    /// The WebAuthn credential as the JSON string the API takes as `credentialJson`.
    case credential(String)
    /// The user dismissed the sheet. Not an error: nothing is shown.
    case cancelled
}

enum PasskeyError: Error, Equatable, Sendable {
    /// Passkeys need iOS 16.
    case unavailable
    /// The server's options could not be turned into a platform request.
    case invalidOptions
    /// There is no window to present the system sheet from.
    case noPresentationAnchor
    /// The system reported a failure; the associated value is its description, for the log.
    case failed(String)
}

/// The system passkey sheets (AuthenticationServices).
protocol PasskeyAuthenticating: Sendable {
    func register(_ request: PasskeyRegistrationRequest) async throws -> PasskeyOutcome
    func authenticate(_ request: PasskeyAssertionRequest) async throws -> PasskeyOutcome
}

/// Stands in where the system has no passkey support.
struct UnavailablePasskeyAuthenticator: PasskeyAuthenticating {
    func register(_ request: PasskeyRegistrationRequest) async throws -> PasskeyOutcome {
        throw PasskeyError.unavailable
    }

    func authenticate(_ request: PasskeyAssertionRequest) async throws -> PasskeyOutcome {
        throw PasskeyError.unavailable
    }
}

/// Conversions between the API's WebAuthn JSON and the platform passkey API. No system calls.
enum PasskeyCodec {

    // MARK: - Options → request parameters

    static func registrationRequest(from options: PasskeyCreationOptions) throws -> PasskeyRegistrationRequest {
        guard !options.rp.id.isEmpty,
              let challenge = Data(base64URLEncoded: options.challenge), !challenge.isEmpty,
              let userID = Data(base64URLEncoded: options.user.id), !userID.isEmpty else {
            throw PasskeyError.invalidOptions
        }

        return PasskeyRegistrationRequest(
            relyingPartyIdentifier: options.rp.id,
            challenge: challenge,
            userName: options.user.name,
            userID: userID,
            excludedCredentialIDs: try credentialIDs(options.excludeCredentials)
        )
    }

    static func assertionRequest(from options: PasskeyRequestOptions) throws -> PasskeyAssertionRequest {
        guard !options.rpId.isEmpty,
              let challenge = Data(base64URLEncoded: options.challenge), !challenge.isEmpty else {
            throw PasskeyError.invalidOptions
        }

        return PasskeyAssertionRequest(
            relyingPartyIdentifier: options.rpId,
            challenge: challenge,
            allowedCredentialIDs: try credentialIDs(options.allowCredentials)
        )
    }

    private static func credentialIDs(_ descriptors: [PasskeyCredentialDescriptor]?) throws -> [Data] {
        try (descriptors ?? []).map { descriptor in
            guard let id = Data(base64URLEncoded: descriptor.id) else {
                throw PasskeyError.invalidOptions
            }
            return id
        }
    }

    // MARK: - Credential → JSON

    static func registrationCredentialJSON(
        credentialID: Data,
        rawClientDataJSON: Data,
        rawAttestationObject: Data
    ) -> String {
        encode(response: [
            "clientDataJSON": rawClientDataJSON.base64URLEncodedString(),
            "attestationObject": rawAttestationObject.base64URLEncodedString()
        ], credentialID: credentialID)
    }

    static func assertionCredentialJSON(
        credentialID: Data,
        rawClientDataJSON: Data,
        rawAuthenticatorData: Data,
        signature: Data,
        userID: Data
    ) -> String {
        encode(response: [
            "clientDataJSON": rawClientDataJSON.base64URLEncodedString(),
            "authenticatorData": rawAuthenticatorData.base64URLEncodedString(),
            "signature": signature.base64URLEncodedString(),
            "userHandle": userID.base64URLEncodedString()
        ], credentialID: credentialID)
    }

    private static func encode(response: [String: String], credentialID: Data) -> String {
        let id = credentialID.base64URLEncodedString()
        let credential: [String: Any] = [
            "id": id,
            "rawId": id,
            "type": "public-key",
            "response": response
        ]
        // Strings and dictionaries of strings always serialize.
        let data = (try? JSONSerialization.data(withJSONObject: credential, options: [.sortedKeys])) ?? Data()
        return String(data: data, encoding: .utf8) ?? ""
    }
}

extension Data {
    /// Decodes base64url (RFC 4648 §5), with or without padding.
    init?(base64URLEncoded string: String) {
        var base64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        self.init(base64Encoded: base64)
    }

    /// Encodes as base64url (RFC 4648 §5) without padding.
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
