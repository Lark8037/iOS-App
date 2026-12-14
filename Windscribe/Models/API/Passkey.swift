//
//  Passkey.swift
//  Windscribe
//
//  Created by Codescribe on 2026-11-24.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation

/// A WebAuthn credential reference (`excludeCredentials` / `allowCredentials`).
struct PasskeyCredentialDescriptor: Decodable, Equatable, Sendable {
    /// Credential ID, base64url without padding.
    let id: String
}

/// `PublicKeyCredentialCreationOptions`, limited to what the platform request needs.
/// Binary values are base64url without padding.
struct PasskeyCreationOptions: Decodable, Equatable, Sendable {
    struct RelyingParty: Decodable, Equatable, Sendable {
        let id: String
    }

    struct User: Decodable, Equatable, Sendable {
        let id: String
        let name: String
    }

    let rp: RelyingParty
    let user: User
    let challenge: String
    let excludeCredentials: [PasskeyCredentialDescriptor]?
}

/// `PublicKeyCredentialRequestOptions`, limited to what the platform request needs.
struct PasskeyRequestOptions: Decodable, Equatable, Sendable {
    let challenge: String
    let rpId: String
    let allowCredentials: [PasskeyCredentialDescriptor]?
}

/// Answer of `Passkeys/register_options` and `Passkeys/add_options`.
struct PasskeyRegisterOptions: Decodable, Equatable, Sendable {
    let challengeId: String
    /// The account's username; server-generated (`0x…`) for an anonymous signup.
    let username: String?
    let options: PasskeyCreationOptions

    enum CodingKeys: String, CodingKey {
        case data
        case challengeId = "challenge_id"
        case username, options
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let data = try container.nestedContainer(keyedBy: CodingKeys.self, forKey: .data)
        challengeId = try data.decode(String.self, forKey: .challengeId)
        username = try data.decodeIfPresent(String.self, forKey: .username)
        options = try data.decode(PasskeyCreationOptions.self, forKey: .options)
    }
}

/// Answer of `Passkeys/login_options`.
struct PasskeyLoginOptions: Decodable, Equatable, Sendable {
    let challengeId: String
    let options: PasskeyRequestOptions

    enum CodingKeys: String, CodingKey {
        case data
        case challengeId = "challenge_id"
        case options
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let data = try container.nestedContainer(keyedBy: CodingKeys.self, forKey: .data)
        challengeId = try data.decode(String.self, forKey: .challengeId)
        options = try data.decode(PasskeyRequestOptions.self, forKey: .options)
    }
}

/// One passkey of the signed-in account.
struct Passkey: Decodable, Equatable, Identifiable, Sendable {
    let id: Int
    let name: String?
    /// Unix seconds.
    let createdAt: Int
    /// Unix seconds; nil when the passkey has not signed in yet.
    let lastUsedAt: Int?

    enum CodingKeys: String, CodingKey {
        case id, name
        case createdAt = "created_at"
        case lastUsedAt = "last_used_at"
    }
}

/// Answer of `GET /Passkeys`.
struct PasskeyList: Decodable, Equatable, Sendable {
    let passkeys: [Passkey]
    /// The account has no password: a passkey is its only way to sign in.
    let passwordless: Bool
    /// A hashed account: its password is its own `0x…` username. An anonymous passkey account
    /// has the same username shape but is passwordless, not hashed. Nil when the API did not say.
    let hashedAccount: Bool?

    enum CodingKeys: String, CodingKey {
        case data, passkeys, passwordless
        case hashedAccount = "hashed_account"
    }

    /// Whether this is a hashed account. When the API did not say, an account that has a
    /// password and a hash-shaped username is taken for one; a passwordless account never is.
    func isHashedAccount(usernameLooksHashed: Bool) -> Bool {
        hashedAccount ?? (!passwordless && usernameLooksHashed)
    }

    init(passkeys: [Passkey], passwordless: Bool, hashedAccount: Bool? = nil) {
        self.passkeys = passkeys
        self.passwordless = passwordless
        self.hashedAccount = hashedAccount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let data = try container.nestedContainer(keyedBy: CodingKeys.self, forKey: .data)
        passkeys = try data.decode([Passkey].self, forKey: .passkeys)
        passwordless = try data.decode(Int.self, forKey: .passwordless) == 1
        hashedAccount = try data.decodeIfPresent(Int.self, forKey: .hashedAccount).map { $0 == 1 }
    }
}

/// What `GET /Passkeys` tells about the signed-in account. The one place that tells an API
/// without passkeys from a request that failed.
enum PasskeyAccountState: Equatable, Sendable {
    /// The API answered: whether the account has a password, whether it is a hashed account.
    case known(PasskeyList)
    /// The API has no passkey endpoints, so no account on it has a passkey or lacks a password.
    /// The app behaves as it did before passkeys.
    case unsupported
    /// The request failed (no network, timeout, failover, a refused session). Nothing is known,
    /// so nothing may be guessed: a password or hash prompt could be one the account cannot answer.
    case unknown

    /// An API without the Passkeys controller answers 404 with the body `null`, which is not the
    /// JSON object every API answer is; wsnet and `APIUtil` report that as `parsingError`.
    /// Every other failure is a request that did not get through or was refused.
    init(result: Result<PasskeyList, Error>) {
        switch result {
        case .success(let list):
            self = .known(list)
        case .failure(Errors.parsingError):
            self = .unsupported
        case .failure:
            self = .unknown
        }
    }
}

/// Answer of `Passkeys/reauth`: a single-use token a passwordless account sends
/// wherever the current password is required.
struct PasskeyReauthToken: Decodable, Equatable, Sendable {
    let token: String

    enum CodingKeys: String, CodingKey {
        case data
        case token = "reauth_token"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let data = try container.nestedContainer(keyedBy: CodingKeys.self, forKey: .data)
        token = try data.decode(String.self, forKey: .token)
    }
}
