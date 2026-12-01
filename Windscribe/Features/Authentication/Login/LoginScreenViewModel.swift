//
//  LoginScreenViewModel.swift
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
final class LoginScreenViewModel {

    // MARK: - State (read by the view)

    var username = ""
    var password = ""
    var twoFactorCode = ""
    var accountHash = ""
    var showFileImporter = false
    var selectedTab: AuthTab = .standard
    var showLoadingView = false
    var failedState: LoginErrorState?
    var show2FAField = false
    var showCaptchaPopup = false
    var captchaData: CaptchaPopupModel?
    var showRestrictiveNetworkModal = false

    var isContinueButtonEnabled: Bool {
        switch selectedTab {
        case .standard:
            return username.count > 2 && password.count > 2
        case .hashed:
            return !accountHash.isEmpty
        }
    }

    // MARK: - Dependencies (injected via init — protocols only)

    private let loginAuthenticating: any LoginAuthenticating
    private let passkeyAuthenticating: any PasskeyAuthenticating
    private let userDataProviding: any UserDataProviding
    private let emergencyConnecting: any EmergencyConnecting
    private let protocolManaging: any ProtocolManaging
    private let connectivityObserving: any ConnectivityObserving
    private let logger: any LogStoring
    private let mainRouting: any MainRouting
    private let now: () -> Date

    // MARK: - Private vars

    private var secureToken = ""
    private var isObserving = false
    private var isPasskeyLogin = false
    /// An assertion the server has not judged yet. A login refused for its token or captcha (708)
    /// leaves the passkey challenge unspent, so the assertion is sent again with a new token
    /// instead of opening a second sheet.
    private var pendingPasskey: PendingPasskey?
    /// New tokens fetched after a 708 since the user tapped the passkey button.
    private var passkeyTokenRefreshes = 0
    /// Whether this tap may still start over by itself. Reset only by the passkey button.
    private var mayRestartPasskeyLogin = true

    private struct PendingPasskey {
        let credentialJson: String
        let challengeId: String
        let obtainedAt: Date
        /// Whether the server has already answered a login with this assertion (with 708).
        var wasSent = false
    }

    private enum PasskeyToken {
        /// A token is ready and needs no captcha.
        case ready
        /// A captcha is on screen; the flow continues from `submitCaptcha`.
        case captchaShown
        /// The token could not be fetched; the error is on screen.
        case failed
    }

    /// The auth token lives 60 seconds, less than a slow passkey sheet (another device, a QR code).
    private static let maxPasskeyTokenRefreshes = 2
    /// The lifetime of a passkey challenge on the server.
    private static let passkeyChallengeLifetime: TimeInterval = 5 * 60

    /// The running passkey sign-in, from the token request to routing.
    private(set) var passkeyTask: Task<Void, Never>?

    // MARK: - Init

    init(
        loginAuthenticating: any LoginAuthenticating,
        passkeyAuthenticating: any PasskeyAuthenticating,
        userDataProviding: any UserDataProviding,
        emergencyConnecting: any EmergencyConnecting,
        protocolManaging: any ProtocolManaging,
        connectivityObserving: any ConnectivityObserving,
        logger: any LogStoring,
        mainRouting: any MainRouting,
        now: @escaping () -> Date = Date.init
    ) {
        self.loginAuthenticating = loginAuthenticating
        self.passkeyAuthenticating = passkeyAuthenticating
        self.userDataProviding = userDataProviding
        self.emergencyConnecting = emergencyConnecting
        self.protocolManaging = protocolManaging
        self.connectivityObserving = connectivityObserving
        self.logger = logger
        self.mainRouting = mainRouting
        self.now = now
    }

    // MARK: - Lifecycle

    func startObservers() async {
        guard !isObserving else { return }
        isObserving = true
        defer { isObserving = false }

        async let network: () = observeNetworkChanges()

        _ = await (network)
    }

    // MARK: - Actions (called by the view)

    func clearError() {
        failedState = nil
    }

    func submitTwoFactorCode(_ code: String) {
        twoFactorCode = code
        showLoadingView = true
        failedState = nil

        let loginUsername = selectedTab == .hashed ? accountHash : username
        let loginPassword = selectedTab == .hashed ? accountHash : password

        loginWithCredentials(
            username: loginUsername,
            password: loginPassword,
            code2fa: code,
            secureToken: secureToken
        )
    }

    func loadHashFromFile(_ data: Data) {
        accountHash = loginAuthenticating.hash(from: data)
    }

    func continueButtonTapped() {
        let loginUsername: String
        let loginPassword: String

        switch selectedTab {
        case .standard:
            if username.contains("@") {
                failedState = .username(TextsAsset.SignInError.usernameExpectedEmailProvided)
                return
            }
            loginUsername = username
            loginPassword = password
        case .hashed:
            guard !accountHash.isEmpty else { return }
            loginUsername = accountHash
            loginPassword = accountHash
        }

        isPasskeyLogin = false
        failedState = nil
        showLoadingView = true

        Task {
            do {
                let tokenResponse = try await loginAuthenticating.authTokenLogin(username: loginUsername, useAsciiCaptcha: false)
                logger.logI("LoginViewModel", "Token received: \(tokenResponse.data.token.redacted)")
                secureToken = tokenResponse.data.token

                if let captcha = tokenResponse.data.captcha {
                    logger.logI("LoginViewModel", "Captcha required before login.")
                    if let popupModel = CaptchaPopupModel(from: captcha) {
                        captchaData = popupModel
                        showCaptchaPopup = true
                    } else {
                        logger.logE("LoginViewModel", "Failed to decode captcha images.")
                        failedState = .network(TextsAsset.Authentication.captchaImageDecodingFailed)
                    }
                    showLoadingView = false
                    return
                }

                let code2fa = show2FAField && !twoFactorCode.isEmpty ? twoFactorCode : ""
                loginWithCredentials(
                    username: loginUsername,
                    password: loginPassword,
                    code2fa: code2fa,
                    secureToken: secureToken
                )
            } catch {
                logger.logE("LoginViewModel", "Failed to get auth token: \(error)")
                failedState = .network("\(TextsAsset.Authentication.tokenRetrievalFailed) \(error)")
                showLoadingView = false
            }
        }
    }

    func submitCaptcha(captchaSolution: CGFloat, trailX: [CGFloat], trailY: [CGFloat]) {
        showCaptchaPopup = false
        showLoadingView = true

        let solution = "\(Int(captchaSolution))"

        if isPasskeyLogin {
            passkeyTask = Task {
                await loginWithPasskey(captchaSolution: solution, captchaTrailX: trailX, captchaTrailY: trailY)
            }
            return
        }

        let loginUsername = selectedTab == .hashed ? accountHash : username
        let loginPassword = selectedTab == .hashed ? accountHash : password
        let code2fa = show2FAField ? twoFactorCode : ""

        loginWithCredentials(
            username: loginUsername,
            password: loginPassword,
            code2fa: code2fa,
            secureToken: secureToken,
            captchaSolution: solution,
            captchaTrailX: trailX,
            captchaTrailY: trailY
        )
    }

    /// Signs in with a passkey the system offers; no username is entered.
    /// Order: token, captcha, options, system sheet, login. A captcha is solved before the sheet
    /// opens, so a wrong captcha never costs a second sheet.
    func passkeyButtonTapped() {
        isPasskeyLogin = true
        pendingPasskey = nil
        passkeyTokenRefreshes = 0
        mayRestartPasskeyLogin = true
        failedState = nil
        showLoadingView = true

        passkeyTask = Task {
            guard await requestPasskeyToken() == .ready else { return }
            await loginWithPasskey()
        }
    }

    // MARK: - Private helpers

    private func requestPasskeyToken() async -> PasskeyToken {
        do {
            let tokenResponse = try await loginAuthenticating.authTokenLogin(username: "", useAsciiCaptcha: false)
            logger.logI("LoginViewModel", "Token received: \(tokenResponse.data.token.redacted)")
            secureToken = tokenResponse.data.token

            guard let captcha = tokenResponse.data.captcha else { return .ready }

            logger.logI("LoginViewModel", "Captcha required before passkey login.")
            showLoadingView = false
            if let popupModel = CaptchaPopupModel(from: captcha) {
                captchaData = popupModel
                showCaptchaPopup = true
                return .captchaShown
            }
            logger.logE("LoginViewModel", "Failed to decode captcha images.")
            failedState = .network(TextsAsset.Authentication.captchaImageDecodingFailed)
        } catch {
            logger.logE("LoginViewModel", "Failed to get auth token: \(error)")
            failedState = .network("\(TextsAsset.Authentication.tokenRetrievalFailed) \(error)")
            showLoadingView = false
        }
        return .failed
    }

    private func loginWithPasskey(
        captchaSolution: String = "",
        captchaTrailX: [CGFloat] = [],
        captchaTrailY: [CGFloat] = []
    ) async {
        do {
            var passkey: PendingPasskey
            if let pendingPasskey {
                passkey = pendingPasskey
            } else {
                let loginOptions = try await loginAuthenticating.passkeyLoginOptions()
                let request = try PasskeyCodec.assertionRequest(from: loginOptions.options)

                guard case let .credential(credentialJson) = try await passkeyAuthenticating.authenticate(request) else {
                    logger.logI("LoginViewModel", "Passkey sheet dismissed.")
                    showLoadingView = false
                    return
                }
                passkey = PendingPasskey(
                    credentialJson: credentialJson,
                    challengeId: loginOptions.challengeId,
                    obtainedAt: now()
                )
            }
            pendingPasskey = nil

            var captcha = (solution: captchaSolution, trailX: captchaTrailX, trailY: captchaTrailY)
            let session: SessionModel
            while true {
                do {
                    session = try await loginAuthenticating.loginWithPasskey(
                        credentialJson: passkey.credentialJson,
                        challengeId: passkey.challengeId,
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
                    // assertion is still good: get a new token and send it again.
                    logger.logI("LoginViewModel", "Token or captcha refused; keeping the passkey assertion for the retry.")
                    passkeyTokenRefreshes += 1
                    passkey.wasSent = true
                    pendingPasskey = passkey

                    switch await requestPasskeyToken() {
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
                } catch let Errors.apiError(apiError)
                            where apiError.errorCode == APIError.passkeyLoginFailedCode
                            && passkey.wasSent
                            && mayRestartPasskeyLogin
                            && now().timeIntervalSince(passkey.obtainedAt) > Self.passkeyChallengeLifetime {
                    // The kept assertion outlived its challenge while captchas were being solved.
                    // Start over, once per tap; any other refusal is shown.
                    logger.logI("LoginViewModel", "Kept passkey assertion expired; restarting the passkey login.")
                    mayRestartPasskeyLogin = false
                    failedState = nil
                    guard await requestPasskeyToken() == .ready else { return }
                    await loginWithPasskey()
                    return
                }
            }

            await loginAuthenticating.completePasskeyLogin(session: session)
            logger.logI("LoginViewModel", "Passkey login successful, preparing user data for \(session.username)")
            await prepareUserData()
        } catch {
            logger.logE("LoginViewModel", "Failed to login with a passkey: \(error)")
            handleLoginError(error)
            showLoadingView = false
        }
    }

    private func loginWithCredentials(
        username: String,
        password: String,
        code2fa: String,
        secureToken: String,
        captchaSolution: String = "",
        captchaTrailX: [CGFloat] = [],
        captchaTrailY: [CGFloat] = []
    ) {
        Task {
            do {
                let session = try await loginAuthenticating.login(
                    username: username,
                    password: password,
                    code2fa: code2fa,
                    secureToken: secureToken,
                    captchaSolution: captchaSolution,
                    captchaTrailX: captchaTrailX,
                    captchaTrailY: captchaTrailY
                )
                await handleSuccessfulLogin(session: session)
            } catch {
                logger.logE("LoginViewModel", "Failed to login: \(error)")
                handleLoginError(error)
                showLoadingView = false
            }
        }
    }

    private func handleSuccessfulLogin(session: SessionModel) async {
        await loginAuthenticating.completeLogin(session: session)
        logger.logI("LoginViewModel", "Login successful, preparing user data for \(session.username)")
        await prepareUserData()
    }

    private func prepareUserData() async {
        do {
            try await userDataProviding.prepareUserData()
            logger.logI("LoginViewModel", "User data is ready")

            if await emergencyConnecting.checkEmergencyConnectCleaning() {
                logger.logI("LoginViewModel", "disconnectFromEmergencyConnect for getNextProtocol")
                await protocolManaging.refreshProtocols(shouldReset: true, shouldReconnect: false)
            }

            showLoadingView = false
            mainRouting.routeToMainView()
        } catch {
            loginAuthenticating.clearSession()
            logger.logE("LoginViewModel", "Failed to prepare user data: \(error)")
            showLoadingView = false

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

    private func handleLoginError(_ error: Error) {
        switch error {
        case Errors.invalid2FA:
            failedState = .twoFactor(TextsAsset.twoFactorInvalidError)
        case Errors.twoFactorRequired:
            failedState = .twoFactor(TextsAsset.twoFactorRequiredError)
            show2FAField = true
        case Errors.failOverFailed:
            failedState = .api("")
            showRestrictiveNetworkModal = true
        case let Errors.apiError(e):
            failedState = .api(e.errorMessage ?? TextsAsset.unknownAPIError)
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
            if appNetwork.status == .connected {
                failedState = nil
            }
        }
    }
}
