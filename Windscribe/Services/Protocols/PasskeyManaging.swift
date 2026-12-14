//
//  PasskeyManaging.swift
//  Windscribe
//
//  Created by Codescribe on 2026-11-25.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation

/// The signed-in account's passkeys: list, add, remove, and re-authentication with one.
protocol PasskeyManaging: Sendable {
    func passkeys() async throws -> PasskeyList
    /// Whether the account has a password and is a hashed one, or why that is not known.
    func accountState() async -> PasskeyAccountState
    /// Creation options for a new passkey. `currentPassword` is empty for an account without a password.
    func addOptions(currentPassword: String) async throws -> PasskeyRegisterOptions
    func add(credentialJson: String, challengeId: String, name: String) async throws
    func delete(id: Int) async throws
    /// Request options for an assertion, here used to re-authenticate.
    func loginOptions() async throws -> PasskeyLoginOptions
    /// Trades an assertion for a single-use token that stands in for the current password.
    func reauthToken(credentialJson: String, challengeId: String) async throws -> String
}

extension PasskeyManaging {
    /// Re-authenticates an account without a password: one assertion sheet, one token.
    /// The token goes wherever the API asks for the current password, and is spent by one request.
    /// - Returns: nil when the user dismissed the sheet.
    func reauthenticate(with authenticator: any PasskeyAuthenticating) async throws -> String? {
        let loginOptions = try await loginOptions()
        let request = try PasskeyCodec.assertionRequest(from: loginOptions.options)

        guard case let .credential(credentialJson) = try await authenticator.authenticate(request) else {
            return nil
        }
        return try await reauthToken(credentialJson: credentialJson, challengeId: loginOptions.challengeId)
    }
}

/// Adapter over the legacy API manager.
final class LegacyPasskeyManager: PasskeyManaging, @unchecked Sendable {
    private let apiManager: APIManager

    init(apiManager: APIManager) {
        self.apiManager = apiManager
    }

    func passkeys() async throws -> PasskeyList {
        try await apiManager.getPasskeys()
    }

    func accountState() async -> PasskeyAccountState {
        await apiManager.passkeyAccountState()
    }

    func addOptions(currentPassword: String) async throws -> PasskeyRegisterOptions {
        try await apiManager.passkeyAddOptions(currentPassword: currentPassword)
    }

    func add(credentialJson: String, challengeId: String, name: String) async throws {
        _ = try await apiManager.addPasskey(credentialJson: credentialJson, challengeId: challengeId, name: name)
    }

    func delete(id: Int) async throws {
        _ = try await apiManager.deletePasskey(id: id)
    }

    func loginOptions() async throws -> PasskeyLoginOptions {
        try await apiManager.passkeyLoginOptions()
    }

    func reauthToken(credentialJson: String, challengeId: String) async throws -> String {
        try await apiManager.passkeyReauth(credentialJson: credentialJson, challengeId: challengeId).token
    }
}
