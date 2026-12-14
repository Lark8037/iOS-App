//
//  AccountViewModel.swift
//  Windscribe
//
//  Created by Codescribe on 2026-06-09.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import Observation

/// How the account confirms that it wants to be deleted.
enum AccountDeletionMethod: Equatable {
    /// An input dialog: password, account hash, or Apple sign-in.
    case dialog(AccountInputDialog)
    /// The account has no password: one of its passkeys confirms.
    case passkey
    /// Whether the account has a password could not be read. Nothing is asked for: any prompt
    /// could be one the account cannot answer. The user can try again.
    case unknown
}

@available(iOS 17.0, *)
@Observable
@MainActor
final class AccountViewModel {

    // MARK: - State (read by the view)
    var sections: [AccountSectionModel] = []
    var loadingState: AccountState = .initial
    var alertMessage: AccountSettingsAlertContent?
    var accountEmailStatus: AccountEmailStatusType = .unknown
    var shouldShowResetPasswordButton = false
    var resetPasswordButtonHidden = false
    var showPasswordResetSuccess = false
    var showPasskeys = false

    private var isObserving = false
    /// From `GET /Passkeys`; nil until that call has returned. It says whether the account has a
    /// password and whether it is a hashed account, which the username alone cannot: an
    /// anonymous passkey account has a `0x…` username too.
    private var passkeyState: PasskeyAccountState?
    /// The running deletion confirmed with a passkey.
    private(set) var passkeyTask: Task<Void, Never>?

    var shouldShowAddEmailButton: Bool {
        guard let session = sessionProvider.session else { return false }
        return session.email.isEmpty && !isHashedAccount(session)
    }

    var shouldShowUpgradeButton: Bool {
        guard let session = sessionProvider.session else { return false }
        return !session.isUserPro
    }

    var shouldShowDeleteAccountButton: Bool {
        return sessionProvider.session != nil
    }

    var accountDeletionDialog: AccountInputDialog {
        if let session = sessionProvider.session, isHashedAccount(session) {
            return .accountHash
        } else if preferencesReading.ssoProvider == "apple" {
            return .appleSSO
        }
        return .password
    }

    // MARK: - Dependencies (injected via init — protocols only)
    private let hapticFeedback: any HapticFeedbacking
    private let sessionProvider: any SessionProviding
    private let accountManager: any AccountManaging
    private let preferencesReading: any PreferencesReading
    private let logger: any LogStoring
    private let ssoManaging: any SSOManaging
    private let passkeyManaging: any PasskeyManaging
    private let passkeyAuthenticating: any PasskeyAuthenticating

    // MARK: - Init

    init(hapticFeedback: any HapticFeedbacking,
         sessionProvider: any SessionProviding,
         accountManager: any AccountManaging,
         preferencesReading: any PreferencesReading,
         ssoManaging: any SSOManaging,
         passkeyManaging: any PasskeyManaging,
         passkeyAuthenticating: any PasskeyAuthenticating,
         logger: any LogStoring) {
        self.hapticFeedback = hapticFeedback
        self.sessionProvider = sessionProvider
        self.accountManager = accountManager
        self.preferencesReading = preferencesReading
        self.ssoManaging = ssoManaging
        self.passkeyManaging = passkeyManaging
        self.passkeyAuthenticating = passkeyAuthenticating
        self.logger = logger

        if let session = sessionProvider.session {
            update(from: session)
        }
    }

    // MARK: - Lifecycle

    func startObservers() async {
        guard !isObserving else { return }
        isObserving = true
        defer { isObserving = false }

        async let session: () = observeSession()

        _ = await (session)
    }

    func loadSession() async {
        loadingState = .loading(isFullScreen: true)

        if let session = sessionProvider.session {
            update(from: session)
        }

        do {
            try await accountManager.refreshSession()
            if let session = sessionProvider.session {
                update(from: session)
                loadingState = .success
            }
        } catch {
            guard let session = sessionProvider.session else {
                loadingState = .error(error.localizedDescription)
                logger.logE("AccountViewModel", "Failed to load session: \(error)")
                return
            }
            update(from: session)
            loadingState = .success
        }

        await loadPasskeyState()
    }

    func observeSession() async {
        for await session in sessionProvider.sessionUpdates {
            guard let session else { continue }
            update(from: session)
            if loadingState == .initial || loadingState == .loading(isFullScreen: true) {
                loadingState = .success
            }
        }
    }

    // MARK: - Actions (called by the view)

    func actionSelected() {
        hapticFeedback.run(level: .medium)
    }

    func handleRowAction(_ action: AccountRowAction) {
        actionSelected()

        switch action {
        case .resendEmail:
            resendConfirmationEmail()
        case .openPasskeys:
            showPasskeys = true
        default:
            break
        }
    }

    func resendConfirmationEmail() {
        loadingState = .loading(isFullScreen: false)

        Task {
            do {
                try await accountManager.resendConfirmationEmail()
                loadingState = .success
                alertMessage = AccountSettingsAlertContent(
                    title: TextsAsset.ConfirmationEmailSentAlert.title,
                    message: TextsAsset.ConfirmationEmailSentAlert.message,
                    buttonText: TextsAsset.okay
                )
            } catch {
                loadingState = .error(error.localizedDescription)
                alertMessage = AccountSettingsAlertContent(
                    title: TextsAsset.ConfirmationEmailSentAlert.title,
                    message: fetchErrorMessage(from: error),
                    buttonText: TextsAsset.okay
                )
            }
        }
    }

    func confirmCancelAccount(password: String) {
        cancelAccount(password: password)
    }

    /// Chooses how this account confirms its deletion. An account without a password is never
    /// asked for one: it confirms with a passkey. Against an API without passkeys the prompts
    /// are as they always were. When the request failed, no prompt is chosen, for any kind of account: a named passkey account looks like an ordinary one and an
    /// anonymous one like a hashed one, so a guess can ask for a password or hash that does not exist.
    func accountDeletionMethod() async -> AccountDeletionMethod {
        if passkeyState == nil || passkeyState == .unknown {
            loadingState = .loading(isFullScreen: false)
            await loadPasskeyState()
            loadingState = .success
        }

        switch passkeyState {
        case .known(let list):
            return list.passwordless ? .passkey : .dialog(accountDeletionDialog)
        case .unsupported:
            // An API without passkeys has no passwordless accounts: the prompts are as before.
            return .dialog(accountDeletionDialog)
        case .unknown, .none:
            // Apple sign-in confirms with Apple, whatever the account's passkeys are.
            return preferencesReading.ssoProvider == "apple" ? .dialog(.appleSSO) : .unknown
        }
    }

    /// Deletes an account without a password: a passkey sheet, then a single-use token
    /// sent where the password would go. The deletion belongs to the screen: once the screen
    /// is gone (`screenDisappeared`) it is not requested any more.
    func confirmCancelAccountWithPasskey() {
        loadingState = .loading(isFullScreen: false)

        passkeyTask?.cancel()
        passkeyTask = Task {
            do {
                guard let token = try await passkeyManaging.reauthenticate(with: passkeyAuthenticating) else {
                    logger.logI("AccountViewModel", "Passkey sheet dismissed.")
                    loadingState = .success
                    return
                }
                guard !Task.isCancelled else {
                    logger.logI("AccountViewModel", "Account screen closed; the account is not deleted.")
                    loadingState = .success
                    return
                }
                try await accountManager.cancelAccount(password: token)
                // The account is gone on the server: sign out wherever the user is by now.
                loadingState = .success
                accountManager.logoutUser()
            } catch {
                guard !Task.isCancelled else {
                    logger.logI("AccountViewModel", "Account screen closed during the passkey deletion: \(error)")
                    loadingState = .success
                    return
                }
                logger.logE("AccountViewModel", "Failed to delete the account with a passkey: \(error)")
                loadingState = .error(error.localizedDescription)
                alertMessage = AccountSettingsAlertContent(
                    title: TextsAsset.error,
                    message: fetchErrorMessage(from: error),
                    buttonText: TextsAsset.okay
                )
            }
        }
    }

    /// The Account screen went away: a deletion confirmed with a passkey that has not reached
    /// the server yet must not finish, and sign the user out, from wherever they are by then.
    func screenDisappeared() {
        passkeyTask?.cancel()
    }

    func confirmCancelAccountWithAppleSSO() {
        loadingState = .loading(isFullScreen: false)

        Task {
            do {
                let token = try await ssoManaging.reauthenticate()
                loadingState = .success
                try await accountManager.cancelSSOAccount(ssoToken: token)
                accountManager.logoutUser()
            } catch {
                loadingState = .error(error.localizedDescription)
                alertMessage = AccountSettingsAlertContent(
                    title: TextsAsset.error,
                    message: self.fetchErrorMessage(from: error),
                    buttonText: TextsAsset.okay)
            }
        }
    }

    private func cancelAccount(password: String, shouldShowLoading: Bool = true) {
        loadingState = .loading(isFullScreen: false)

        Task {
            do {
                try await accountManager.cancelAccount(password: password)
                loadingState = .success
                accountManager.logoutUser()
            } catch {
                loadingState = .error(error.localizedDescription)
                alertMessage = AccountSettingsAlertContent(
                    title: TextsAsset.error,
                    message: fetchErrorMessage(from: error),
                    buttonText: TextsAsset.okay
                )
            }
        }
    }

    func verifyLazyLogin(code: String) {
        loadingState = .loading(isFullScreen: false)

        Task {
            do {
                try await accountManager.verifyLazyLogin(code: code)
                loadingState = .success
                alertMessage = AccountSettingsAlertContent(
                    title: TextsAsset.Account.lazyLogin,
                    message: TextsAsset.Account.lazyLoginSuccess,
                    buttonText: TextsAsset.okay
                )
            } catch {
                loadingState = .error(error.localizedDescription)
                alertMessage = AccountSettingsAlertContent(
                    title: TextsAsset.error,
                    message: fetchErrorMessage(from: error),
                    buttonText: TextsAsset.okay
                )
            }
        }
    }

    func resetPassword() {
        loadingState = .loading(isFullScreen: false)

        Task {
            guard let session = sessionProvider.session, !session.email.isEmpty else {
                loadingState = .error(TextsAsset.Account.resetPasswordEmailRequired)
                alertMessage = AccountSettingsAlertContent(
                    title: TextsAsset.error,
                    message: TextsAsset.Account.resetPasswordEmailRequired,
                    buttonText: TextsAsset.okay
                )
                return
            }

            do {
                let response = try await accountManager.resetPassword(email: session.email)
                if response.success {
                    loadingState = .success
                    resetPasswordButtonHidden = true
                    showPasswordResetSuccess = true
                } else {
                    loadingState = .error(response.message)
                    alertMessage = AccountSettingsAlertContent(
                        title: TextsAsset.error,
                        message: response.message,
                        buttonText: TextsAsset.okay
                    )
                }
            } catch {
                loadingState = .error(error.localizedDescription)
                alertMessage = AccountSettingsAlertContent(
                    title: TextsAsset.error,
                    message: fetchErrorMessage(from: error),
                    buttonText: TextsAsset.okay
                )
            }
        }
    }

    func dismissPasswordResetSuccess() {
        showPasswordResetSuccess = false
    }

    // MARK: - Private helpers

    /// A hashed account, by the API's word when it has given it, else by the username's shape.
    private func isHashedAccount(_ session: SessionModel) -> Bool {
        guard case .known(let list) = passkeyState else { return session.isHashAuth }
        return list.isHashedAccount(usernameLooksHashed: session.isHashAuth)
    }

    /// Reads the account's passkey state and rebuilds the rows that depend on it.
    private func loadPasskeyState() async {
        passkeyState = await passkeyManaging.accountState()
        if let session = sessionProvider.session {
            update(from: session)
        }
    }

    private func update(from session: SessionModel) {
        sections = [
            .init(type: .info, items: infoRows(from: session)),
            .init(type: .plan, items: AccountRowModel.planRows(from: session)),
            .init(type: .other, items: otherRows())
        ]
        accountEmailStatus = calculateEmailStatus(from: session)

        let ssoProvider = preferencesReading.ssoProvider
        shouldShowResetPasswordButton = (ssoProvider == "apple" || ssoProvider == "google") && !session.email.isEmpty && session.emailStatus
    }

    private func infoRows(from session: SessionModel) -> [AccountRowModel] {
        var infoRows: [AccountRowModel] = [
            .init(
                type: .textRow(
                    title: isHashedAccount(session) ? TextsAsset.Authentication.hash : TextsAsset.Authentication.username,
                    value: session.username
                ),
                action: nil,
                copyable: true
            )
        ]

        guard !isHashedAccount(session) else { return infoRows }

        if session.email.isEmpty {
            infoRows.append(.init(
                type: .textRow(
                    title: TextsAsset.email,
                    value: TextsAsset.General.none
                ),
                action: nil
            ))
        } else if !session.emailStatus {
            infoRows.append(.init(
                type: .confirmEmail(email: session.email),
                action: nil
            ))
        } else {
            infoRows.append(.init(
                type: .textRow(
                    title: TextsAsset.email,
                    value: session.email
                ),
                action: nil
            ))
        }

        return infoRows
    }

    private func otherRows() -> [AccountRowModel] {
        var rows: [AccountRowModel] = [
            .init(type: .navigation(title: TextsAsset.Account.lazyLogin,
                                    subtitle: TextsAsset.Account.lazyLoginDescription),
                  action: .openLazyLogin)
        ]
        // Not offered against an API that has no passkeys.
        if passkeyState != .unsupported {
            rows.append(.init(type: .navigation(title: TextsAsset.Passkey.title,
                                                subtitle: TextsAsset.Passkey.rowDescription),
                              action: .openPasskeys))
        }
        return rows
    }

    private func calculateEmailStatus(from session: SessionModel) -> AccountEmailStatusType {
        if session.email.isEmpty {
            return .missing
        } else if !session.emailStatus {
            return .unverified
        } else {
            return .verified
        }
    }

    private func fetchErrorMessage(from error: Error) -> String {
        if case let Errors.apiError(apiError) = error {
            return apiError.errorMessage ?? TextsAsset.unknownAPIError
        }
        if error is PasskeyError {
            return TextsAsset.Passkey.requestFailed
        }
        return error.localizedDescription
    }
}
