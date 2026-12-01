//
//  PasskeysScreenViewModel.swift
//  Windscribe
//
//  Created by Codescribe on 2026-11-25.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import Observation

/// What the account must present before a passkey can be added.
enum PasskeyAddPrompt: String, Identifiable {
    case password
    /// A hashed account's password is its hash.
    case accountHash

    var id: String { rawValue }
}

struct PasskeyRowModel: Identifiable, Equatable {
    let id: Int
    let name: String
    let added: String
    let lastUsed: String
}

@available(iOS 17.0, *)
@Observable
@MainActor
final class PasskeysScreenViewModel {

    enum LoadState: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    // MARK: - State (read by the view)

    var rows: [PasskeyRowModel] = []
    var loadState: LoadState = .loading
    var isWorking = false
    var alertMessage: AccountSettingsAlertContent?
    var addPrompt: PasskeyAddPrompt?
    var rowPendingRemoval: PasskeyRowModel?

    /// A single sign-on account has a random password nobody knows, so it cannot confirm the addition.
    var canAddPasskey: Bool {
        loadState == .loaded && !isSSOSession
    }

    var showsSSOExplanation: Bool {
        loadState == .loaded && isSSOSession
    }

    // MARK: - Dependencies (injected via init — protocols only)

    private let passkeyManaging: any PasskeyManaging
    private let passkeyAuthenticating: any PasskeyAuthenticating
    private let sessionProvider: any SessionProviding
    private let preferencesReading: any PreferencesReading
    private let logger: any LogStoring
    private let deviceName: String

    // MARK: - Private vars

    private var isPasswordless = false
    private var isHashedAccount = false

    private var isSSOSession: Bool {
        !(preferencesReading.ssoProvider ?? "").isEmpty
    }

    // MARK: - Init

    init(
        passkeyManaging: any PasskeyManaging,
        passkeyAuthenticating: any PasskeyAuthenticating,
        sessionProvider: any SessionProviding,
        preferencesReading: any PreferencesReading,
        logger: any LogStoring,
        deviceName: String
    ) {
        self.passkeyManaging = passkeyManaging
        self.passkeyAuthenticating = passkeyAuthenticating
        self.sessionProvider = sessionProvider
        self.preferencesReading = preferencesReading
        self.logger = logger
        self.deviceName = deviceName
    }

    // MARK: - Actions (called by the view)

    func load() async {
        do {
            let list = try await passkeyManaging.passkeys()
            isPasswordless = list.passwordless
            // The same rule as the Account screen: the API's word, else the username's shape.
            isHashedAccount = list.isHashedAccount(
                usernameLooksHashed: sessionProvider.session?.isHashAuth ?? false
            )
            rows = list.passkeys.map(Self.row)
            loadState = .loaded
        } catch {
            logger.logE("PasskeysViewModel", "Failed to load passkeys: \(error)")
            if loadState != .loaded {
                loadState = .failed(message(from: error))
            }
        }
    }

    /// Starts adding a passkey. Every account first proves it is the owner: with its password
    /// (the hash, for a hashed account), or, without a password, with one of its passkeys. A
    /// session alone must not be able to add a way to sign in.
    ///
    /// The screen runs this, `addPasskey` and `confirmRemoval` in a task it cancels when it
    /// goes away; a cancelled task opens no further sheet and changes nothing on the server.
    func addPasskeyTapped() async {
        guard canAddPasskey else { return }

        guard isPasswordless else {
            addPrompt = isHashedAccount ? .accountHash : .password
            return
        }

        isWorking = true
        do {
            // First sheet: an existing passkey. Its token stands in for the password.
            guard let token = try await passkeyManaging.reauthenticate(with: passkeyAuthenticating) else {
                logger.logI("PasskeysViewModel", "Passkey sheet dismissed.")
                isWorking = false
                return
            }
            guard !Task.isCancelled else {
                logger.logI("PasskeysViewModel", "Passkeys screen closed; no passkey is added.")
                isWorking = false
                return
            }
            // Second sheet: the new passkey.
            await addPasskey(currentPassword: token)
        } catch {
            logger.logE("PasskeysViewModel", "Failed to confirm with a passkey: \(error)")
            isWorking = false
            guard !Task.isCancelled else { return }
            showError(error)
        }
    }

    func addPasskey(currentPassword: String) async {
        addPrompt = nil
        isWorking = true
        defer { isWorking = false }

        do {
            let registerOptions = try await passkeyManaging.addOptions(currentPassword: currentPassword)
            let request = try PasskeyCodec.registrationRequest(from: registerOptions.options)
            guard !Task.isCancelled else {
                logger.logI("PasskeysViewModel", "Passkeys screen closed; no passkey is added.")
                return
            }

            guard case let .credential(credentialJson) = try await passkeyAuthenticating.register(request) else {
                logger.logI("PasskeysViewModel", "Passkey sheet dismissed.")
                return
            }
            guard !Task.isCancelled else {
                logger.logI("PasskeysViewModel", "Passkeys screen closed; the new passkey is not added.")
                return
            }

            try await passkeyManaging.add(
                credentialJson: credentialJson,
                challengeId: registerOptions.challengeId,
                name: deviceName
            )
            await load()
        } catch {
            logger.logE("PasskeysViewModel", "Failed to add a passkey: \(error)")
            guard !Task.isCancelled else { return }
            showError(error)
        }
    }

    func removeTapped(_ row: PasskeyRowModel) {
        rowPendingRemoval = row
    }

    func confirmRemoval() async {
        guard let row = rowPendingRemoval else { return }
        rowPendingRemoval = nil
        isWorking = true
        defer { isWorking = false }

        guard !Task.isCancelled else {
            logger.logI("PasskeysViewModel", "Passkeys screen closed; no passkey is removed.")
            return
        }

        do {
            try await passkeyManaging.delete(id: row.id)
            await load()
        } catch {
            // The server refuses to remove the last passkey of an account without a password.
            logger.logE("PasskeysViewModel", "Failed to remove a passkey: \(error)")
            guard !Task.isCancelled else { return }
            showError(error)
        }
    }

    // MARK: - Private helpers

    private static func row(from passkey: Passkey) -> PasskeyRowModel {
        let name = passkey.name ?? ""
        return PasskeyRowModel(
            id: passkey.id,
            name: name.isEmpty ? TextsAsset.Passkey.unnamed : name,
            added: "\(TextsAsset.Passkey.added): \(date(passkey.createdAt))",
            lastUsed: passkey.lastUsedAt.map { "\(TextsAsset.Passkey.lastUsed): \(date($0))" }
                ?? TextsAsset.Passkey.neverUsed
        )
    }

    private static func date(_ unixSeconds: Int) -> String {
        Date(timeIntervalSince1970: TimeInterval(unixSeconds)).formatted(date: .abbreviated, time: .omitted)
    }

    private func showError(_ error: Error) {
        alertMessage = AccountSettingsAlertContent(
            title: TextsAsset.error,
            message: message(from: error),
            buttonText: TextsAsset.okay
        )
    }

    private func message(from error: Error) -> String {
        switch error {
        case let Errors.apiError(apiError):
            return apiError.errorMessage ?? TextsAsset.unknownAPIError
        case is PasskeyError:
            return TextsAsset.Passkey.requestFailed
        default:
            return (error as? Errors)?.description ?? error.localizedDescription
        }
    }
}
