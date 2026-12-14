//
//  SignUpScreenViewModel.swift
//  Windscribe
//
//  Created by Codescribe on 2026-06-18.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import CoreGraphics
import Foundation
import Observation

@available(iOS 17.0, *)
@Observable
@MainActor
final class SignUpScreenViewModel {

    // MARK: - State (read by the view)

    var username = ""
    var password = ""
    var confirmPassword = ""
    var email = ""
    var voucherCode = ""
    var referralUsername = ""
    var isPremiumUser = false
    var selectedTab: AuthTab = .standard
    var isReferralVisible = false
    var isVoucherVisible = false
    var showLoadingView = false
    var failedState: SignUpErrorState = .none
    var hasBackedUpHash = false
    var accountHash = ""
    var showFileExporter = false
    var showFileImporter = false
    var showCaptchaPopup = false
    var captchaData: CaptchaPopupModel?
    var showEmailWarning = false
    var showRestrictiveNetworkModal = false
    var navigateToLogin = false

    var preImageData: Data { signUpAuthenticating.preImageData }

    var isContinueButtonEnabled: Bool {
        switch selectedTab {
        case .standard:
            return username.count >= 3 && password.count >= 3 && confirmPassword == password
        case .hashed:
            return hasBackedUpHash && !accountHash.isEmpty
        }
    }

    /// A passkey replaces the password, so only the username is needed.
    var isPasskeySignUpEnabled: Bool {
        username.count >= 3
    }

    // MARK: - Dependencies (injected via init — protocols only)

    private let claimGhostAccount: Bool
    private let signUpAuthenticating: any SignUpAuthenticating
    private let passkeyAuthenticating: any PasskeyAuthenticating
    private let userDataProviding: any UserDataProviding
    private let emergencyConnecting: any EmergencyConnecting
    private let protocolManaging: any ProtocolManaging
    private let connectivityObserving: any ConnectivityObserving
    private let logger: any LogStoring
    private let mainRouting: any MainRouting

    // MARK: - Private vars

    private static let generateCooldownInterval: TimeInterval = 1.0
    private var secureToken = ""
    private var lastUsernameGenerateTime: Date = .distantPast
    private var lastPasswordGenerateTime: Date = .distantPast
    private var isObserving = false
    private var passkeySignUp: PasskeySignUp?
    /// A registration the server has not judged yet. A signup refused for its token or captcha
    /// (708) leaves the passkey challenge unspent, so the passkey is sent again with a new token
    /// instead of opening a second sheet.
    private var pendingPasskey: PendingPasskey?
    /// New tokens fetched after a 708 since the user tapped a passkey button.
    private var passkeyTokenRefreshes = 0

    private struct PendingPasskey {
        let credentialJson: String
        let challengeId: String
    }

    private enum PasskeyToken {
        /// A token is ready and needs no captcha.
        case ready
        /// A captcha is on screen; the flow continues from `submitCaptcha`.
        case captchaShown
        /// The token could not be fetched; the error is on screen.
        case failed
    }

    /// The auth token lives 60 seconds, less than a slow passkey sheet.
    private static let maxPasskeyTokenRefreshes = 2

    /// The running passkey sign-up, from the token request to routing.
    private(set) var passkeyTask: Task<Void, Never>?

    private enum PasskeySignUp {
        /// The username the user chose, with the optional email, voucher and referral.
        case named
        /// No username: the server generates one, as for a hashed account.
        case anonymous
    }

    // MARK: - Init

    init(
        claimGhostAccount: Bool,
        signUpAuthenticating: any SignUpAuthenticating,
        passkeyAuthenticating: any PasskeyAuthenticating,
        userDataProviding: any UserDataProviding,
        emergencyConnecting: any EmergencyConnecting,
        protocolManaging: any ProtocolManaging,
        connectivityObserving: any ConnectivityObserving,
        logger: any LogStoring,
        mainRouting: any MainRouting
    ) {
        self.claimGhostAccount = claimGhostAccount
        self.signUpAuthenticating = signUpAuthenticating
        self.passkeyAuthenticating = passkeyAuthenticating
        self.userDataProviding = userDataProviding
        self.emergencyConnecting = emergencyConnecting
        self.protocolManaging = protocolManaging
        self.connectivityObserving = connectivityObserving
        self.logger = logger
        self.mainRouting = mainRouting
        self.isPremiumUser = signUpAuthenticating.isPremiumUser
        regenerateHash()
    }

    // MARK: - Lifecycle

    func startObservers() async {
        guard !isObserving else { return }
        isObserving = true
        defer { isObserving = false }

        async let network: () = observeNetworkChanges()

        _ = await (network)
    }

    // MARK: - Actions

    func clearError() {
        failedState = .none
    }

    func continueButtonTapped(ignoreEmailCheck: Bool) {
        passkeySignUp = nil
        pendingPasskey = nil

        if selectedTab == .hashed {
            signUpWithHash()
            return
        }

        guard validateStandardFields(ignoreEmailCheck: ignoreEmailCheck) else { return }

        failedState = .none
        showLoadingView = true

        if claimGhostAccount {
            claimAccount()
        } else {
            signUpUser()
        }
    }

    func referralViewTapped() {
        isReferralVisible.toggle()
    }

    func voucherViewTapped() {
        isVoucherVisible.toggle()
    }

    func generateUsername() {
        let now = Date()
        guard now.timeIntervalSince(lastUsernameGenerateTime) >= Self.generateCooldownInterval else { return }
        lastUsernameGenerateTime = now

        Task {
            do {
                username = try await signUpAuthenticating.generateRandomUsername()
            } catch {
                logger.logE("SignUpViewModel", "Failed to generate username: \(error)")
            }
        }
    }

    func generatePassword() {
        let now = Date()
        guard now.timeIntervalSince(lastPasswordGenerateTime) >= Self.generateCooldownInterval else { return }
        lastPasswordGenerateTime = now

        Task {
            do {
                let generatedPassword = try await signUpAuthenticating.generateRandomPassword()
                password = generatedPassword
                confirmPassword = generatedPassword
            } catch {
                logger.logE("SignUpViewModel", "Failed to generate password: \(error)")
            }
        }
    }

    func regenerateHash() {
        signUpAuthenticating.regenerateHash()
        accountHash = signUpAuthenticating.accountHash
    }

    func copyHash() {
        signUpAuthenticating.copyHash()
    }

    func loadHashFromFile(_ data: Data) {
        signUpAuthenticating.loadHashFromFile(data)
        accountHash = signUpAuthenticating.accountHash
    }

    func submitCaptcha(captchaSolution: CGFloat, trailX: [CGFloat], trailY: [CGFloat]) {
        showCaptchaPopup = false
        showLoadingView = true

        let solution = "\(Int(captchaSolution))"
        logger.logI("SignUpViewModel", "Submitting captcha solution with offset \(solution)")

        if let passkeySignUp {
            passkeyTask = Task {
                await registerAndSignUpWithPasskey(
                    passkeySignUp,
                    captchaSolution: solution,
                    captchaTrailX: trailX,
                    captchaTrailY: trailY
                )
            }
            return
        }

        if selectedTab == .hashed {
            signUpWithCredentials(
                username: accountHash,
                password: accountHash,
                referringUsername: "",
                email: "",
                voucherCode: voucherCode,
                secureToken: secureToken,
                captchaSolution: solution,
                captchaTrailX: trailX,
                captchaTrailY: trailY
            )
        } else {
            signUpWithCredentials(
                username: username,
                password: password,
                referringUsername: referralUsername,
                email: email,
                voucherCode: voucherCode,
                secureToken: secureToken,
                captchaSolution: solution,
                captchaTrailX: trailX,
                captchaTrailY: trailY
            )
        }
    }

    func isEmailValid(_ email: String) -> Bool {
        let emailRegEx = "^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}$"
        return NSPredicate(format: "SELF MATCHES %@", emailRegEx).evaluate(with: email)
    }

    // MARK: - Private helpers

    private func validateStandardFields(ignoreEmailCheck: Bool) -> Bool {
        if !isUsernameValid(username) {
            showLoadingView = false
            failedState = .username(TextsAsset.usernameValidationError)
            return false
        }

        if password.count < 8 {
            showLoadingView = false
            failedState = .password(TextsAsset.passwordValidationError)
            return false
        }

        if confirmPassword != password {
            showLoadingView = false
            failedState = .confirmPassword(TextsAsset.passwordsDoNotMatch)
            return false
        }

        return validateEmail(ignoreEmailCheck: ignoreEmailCheck)
    }

    private func validateEmail(ignoreEmailCheck: Bool) -> Bool {
        if !email.isEmpty && !isEmailValid(email) {
            showLoadingView = false
            failedState = .email(TextsAsset.emailValidationError)
            return false
        }

        if !ignoreEmailCheck && email.isEmpty {
            showLoadingView = false
            showEmailWarning = true
            return false
        }

        return true
    }

    private func signUpWithHash() {
        guard !accountHash.isEmpty else { return }
        failedState = .none
        showLoadingView = true

        Task {
            do {
                let tokenResponse = try await signUpAuthenticating.authTokenSignup(username: accountHash, useAsciiCaptcha: false)
                secureToken = tokenResponse.data.token

                if let captcha = tokenResponse.data.captcha {
                    if let popupModel = CaptchaPopupModel(from: captcha) {
                        captchaData = popupModel
                        showCaptchaPopup = true
                    } else {
                        failedState = .network(TextsAsset.Authentication.captchaImageDecodingFailed)
                    }
                    showLoadingView = false
                    return
                }

                signUpWithCredentials(
                    username: accountHash,
                    password: accountHash,
                    referringUsername: "",
                    email: "",
                    voucherCode: voucherCode,
                    secureToken: secureToken
                )
            } catch {
                logger.logE("SignUpViewModel", "Hashed signup token failed: \(error)")
                failedState = .network("\(TextsAsset.Authentication.tokenRetrievalFailed) \(error)")
                showLoadingView = false
            }
        }
    }

    private func signUpUser() {
        logger.logD("SignUpViewModel", "Requesting auth token for signup")
        showLoadingView = true

        Task {
            do {
                let tokenResponse = try await signUpAuthenticating.authTokenSignup(username: username, useAsciiCaptcha: false)
                logger.logD("SignUpViewModel", "Token received: \(tokenResponse.data.token.redacted)")
                secureToken = tokenResponse.data.token

                if let captcha = tokenResponse.data.captcha {
                    logger.logI("SignUpViewModel", "Captcha required before signup.")
                    if let popupModel = CaptchaPopupModel(from: captcha) {
                        captchaData = popupModel
                        showCaptchaPopup = true
                    } else {
                        logger.logE("SignUpViewModel", "Failed to decode captcha images.")
                        failedState = .network(TextsAsset.Authentication.captchaImageDecodingFailed)
                    }
                    showLoadingView = false
                    return
                }

                signUpWithCredentials(
                    username: username,
                    password: password,
                    referringUsername: referralUsername,
                    email: email,
                    voucherCode: voucherCode,
                    secureToken: secureToken
                )
            } catch {
                logger.logE("SignUpViewModel", "Failed to get auth token: \(error)")
                failedState = .network("\(TextsAsset.Authentication.tokenRetrievalFailed) \(error)")
                showLoadingView = false
            }
        }
    }

    private func signUpWithCredentials(
        username: String,
        password: String,
        referringUsername: String,
        email: String,
        voucherCode: String,
        secureToken: String,
        captchaSolution: String = "",
        captchaTrailX: [CGFloat] = [],
        captchaTrailY: [CGFloat] = []
    ) {
        Task {
            do {
                let session = try await signUpAuthenticating.signup(
                    username: username,
                    password: password,
                    referringUsername: referringUsername,
                    email: email,
                    voucherCode: voucherCode,
                    secureToken: secureToken,
                    captchaSolution: captchaSolution,
                    captchaTrailX: captchaTrailX,
                    captchaTrailY: captchaTrailY
                )

                await signUpAuthenticating.completeSignup(session: session)
                await prepareUserData()
            } catch {
                logger.logE("SignUpViewModel", "Failed to signup: \(error)")
                handleError(error)
                showLoadingView = false
            }
        }
    }

    private func claimAccount() {
        logger.logD("SignUpViewModel", "Claiming ghost account.")
        showLoadingView = true

        Task {
            do {
                try await signUpAuthenticating.claimAccount(username: username, password: password, email: email)

                if isPremiumUser == false {
                    await getUpdatedUser()
                } else {
                    await prepareUserData(ignoreError: true)
                }
            } catch {
                logger.logD("SignUpViewModel", "Error claiming account. \(error)")
                handleError(error)
            }
        }
    }

    private func getUpdatedUser() async {
        logger.logD("SignUpViewModel", "Getting updated session.")

        do {
            try await signUpAuthenticating.refreshSession()
            showLoadingView = false
            if email.isEmpty == false {
                showEmailWarning = true
            } else {
                mainRouting.routeToMainView()
            }
        } catch {
            logger.logE("SignUpViewModel", "Failed to get updated user: \(error)")
            showLoadingView = false
            mainRouting.routeToMainView()
        }
    }

    private func prepareUserData(ignoreError: Bool = false) async {
        logger.logD("SignUpViewModel", "Preparing user data.")

        do {
            try await userDataProviding.prepareUserData()

            if await emergencyConnecting.checkEmergencyConnectCleaning() {
                logger.logI("LoginViewModel", "disconnectFromEmergencyConnect for getNextProtocol")
                await protocolManaging.refreshProtocols(shouldReset: true, shouldReconnect: false)
            }

            showLoadingView = false
            mainRouting.routeToMainView()
        } catch {
            if ignoreError {
                mainRouting.routeToMainView()
            } else {
                signUpAuthenticating.clearSession()
                switch error {
                case let Errors.apiError(e):
                    failedState = .api(e.errorMessage ?? "")
                case Errors.failOverFailed:
                    showRestrictiveNetworkModal = true
                default:
                    if let error = error as? Errors {
                        failedState = .network(error.description)
                    } else {
                        failedState = .network(error.localizedDescription)
                    }
                }
            }
        }
    }

    private func handleError(_ error: Error) {
        showLoadingView = false
        switch error {
        case Errors.userExists:
            failedState = .username(TextsAsset.usernameIsTaken)
        case Errors.emailExists:
            failedState = .email(TextsAsset.emailIsTaken)
        case Errors.disposableEmail:
            failedState = .email(TextsAsset.disposableEmail)
        case Errors.cannotChangeExistingEmail:
            failedState = .email(TextsAsset.cannotChangeExistingEmail)
        case Errors.failOverFailed:
            failedState = .api("")
            showRestrictiveNetworkModal = true
        case let Errors.apiError(e):
            failedState = .api(e.errorMessage ?? "")
        case is PasskeyError:
            failedState = .api(TextsAsset.Passkey.requestFailed)
        default:
            if let error = error as? Errors {
                failedState = .network(error.description)
            } else {
                failedState = .network(error.localizedDescription)
            }
        }
    }

    private func observeNetworkChanges() async {
        for await appNetwork in connectivityObserving.networkUpdates {
            if case .network = failedState, appNetwork.status == .connected {
                failedState = .none
            }
        }
    }

    private func isUsernameValid(_ username: String) -> Bool {
        let charset = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_")).inverted
        return !username.isEmpty && username.rangeOfCharacter(from: charset) == nil && username.count > 2
    }
}

// MARK: - Passkey sign-up

@available(iOS 17.0, *)
extension SignUpScreenViewModel {
    /// Signs up with the chosen username and a passkey in place of a password.
    func passkeySignUpTapped(ignoreEmailCheck: Bool) {
        // Set before validating: the email warning continues into this flow.
        passkeySignUp = .named
        guard validateUsernameAndEmail(ignoreEmailCheck: ignoreEmailCheck) else { return }
        signUpWithPasskey(.named)
    }

    /// Signs up with a passkey and no username.
    func anonymousPasskeySignUpTapped() {
        signUpWithPasskey(.anonymous)
    }

    /// The email warning's "continue without email".
    func continueWithoutEmail() {
        if passkeySignUp == .named {
            passkeySignUpTapped(ignoreEmailCheck: true)
        } else {
            continueButtonTapped(ignoreEmailCheck: true)
        }
    }

    private func validateUsernameAndEmail(ignoreEmailCheck: Bool) -> Bool {
        if !isUsernameValid(username) {
            showLoadingView = false
            failedState = .username(TextsAsset.usernameValidationError)
            return false
        }

        return validateEmail(ignoreEmailCheck: ignoreEmailCheck)
    }

    /// Order: token, captcha, options, system sheet, signup. A captcha is solved before the sheet
    /// opens, so a wrong captcha never costs a second sheet.
    private func signUpWithPasskey(_ kind: PasskeySignUp) {
        passkeySignUp = kind
        pendingPasskey = nil
        passkeyTokenRefreshes = 0
        failedState = .none
        showLoadingView = true

        passkeyTask = Task {
            guard await requestPasskeyToken(kind) == .ready else { return }
            await registerAndSignUpWithPasskey(kind)
        }
    }

    private func requestPasskeyToken(_ kind: PasskeySignUp) async -> PasskeyToken {
        do {
            let tokenResponse = try await signUpAuthenticating.authTokenSignup(
                username: kind == .named ? username : "",
                useAsciiCaptcha: false
            )
            secureToken = tokenResponse.data.token

            guard let captcha = tokenResponse.data.captcha else { return .ready }

            logger.logI("SignUpViewModel", "Captcha required before passkey signup.")
            showLoadingView = false
            if let popupModel = CaptchaPopupModel(from: captcha) {
                captchaData = popupModel
                showCaptchaPopup = true
                return .captchaShown
            }
            failedState = .network(TextsAsset.Authentication.captchaImageDecodingFailed)
        } catch {
            logger.logE("SignUpViewModel", "Passkey signup token failed: \(error)")
            failedState = .network("\(TextsAsset.Authentication.tokenRetrievalFailed) \(error)")
            showLoadingView = false
        }
        return .failed
    }

    /// A new passkey is only ever created here after a tap or a captcha the user solved for a
    /// flow that has no passkey yet: a refused signup never opens the sheet again by itself,
    /// since each sheet leaves another passkey on the device.
    private func registerAndSignUpWithPasskey(
        _ kind: PasskeySignUp,
        captchaSolution: String = "",
        captchaTrailX: [CGFloat] = [],
        captchaTrailY: [CGFloat] = []
    ) async {
        let isNamed = kind == .named

        do {
            let passkey: PendingPasskey
            if let pendingPasskey {
                passkey = pendingPasskey
            } else {
                let registerOptions = try await signUpAuthenticating.passkeyRegisterOptions(username: isNamed ? username : "")
                let request = try PasskeyCodec.registrationRequest(from: registerOptions.options)

                guard case let .credential(credentialJson) = try await passkeyAuthenticating.register(request) else {
                    logger.logI("SignUpViewModel", "Passkey sheet dismissed.")
                    showLoadingView = false
                    return
                }
                passkey = PendingPasskey(credentialJson: credentialJson, challengeId: registerOptions.challengeId)
            }
            pendingPasskey = nil

            var captcha = (solution: captchaSolution, trailX: captchaTrailX, trailY: captchaTrailY)
            let session: SessionModel
            while true {
                do {
                    session = try await signUpAuthenticating.signupWithPasskey(
                        credentialJson: passkey.credentialJson,
                        challengeId: passkey.challengeId,
                        referringUsername: isNamed ? referralUsername : "",
                        email: isNamed ? email : "",
                        voucherCode: voucherCode,
                        secureToken: secureToken,
                        captchaSolution: captcha.solution,
                        captchaTrailX: captcha.trailX,
                        captchaTrailY: captcha.trailY
                    )
                    break
                } catch let Errors.apiError(apiError)
                            where apiError.errorCode == APIError.invalidCaptchaCode
                            && passkeyTokenRefreshes < Self.maxPasskeyTokenRefreshes {
                    // The token expired while the sheet was up, or the captcha was wrong. The
                    // passkey is still good: get a new token and send it again.
                    logger.logI("SignUpViewModel", "Token or captcha refused; keeping the passkey for the retry.")
                    passkeyTokenRefreshes += 1
                    pendingPasskey = passkey

                    switch await requestPasskeyToken(kind) {
                    case .ready:
                        pendingPasskey = nil
                        captcha = (solution: "", trailX: [], trailY: [])
                    case .captchaShown:
                        // No error behind the new captcha: a token that expired behind a slow
                        // sheet answers 708 too, and that is not the user's mistake.
                        return
                    case .failed:
                        pendingPasskey = nil
                        return
                    }
                }
            }

            await signUpAuthenticating.completePasskeySignup(session: session)
            await prepareUserData()
        } catch {
            logger.logE("SignUpViewModel", "Failed to signup with a passkey: \(error)")
            handleError(error)
            showLoadingView = false
        }
    }
}
