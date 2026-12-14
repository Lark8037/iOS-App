//
//  PasskeyAuthenticationTests.swift
//  WindscribeTests
//
//  Created by Codescribe on 2026-11-24.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Windscribe

// MARK: - Login

@Suite("Passkey login")
@MainActor
struct PasskeyLoginTests {

    @Test("A passkey login goes token, options, sheet, login and routes to the main view")
    func loginSucceeds() async {
        let fixture = PasskeyLoginFixture()

        fixture.viewModel.passkeyButtonTapped()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["authTokenLogin", "passkeyLoginOptions", "loginWithPasskey"])
        #expect(fixture.api.lastAuthTokenUsername == "")
        #expect(await fixture.passkeys.assertionRequests == [
            PasskeyAssertionRequest(
                relyingPartyIdentifier: "windscribe.com",
                challenge: Data([0xfb, 0xff, 0xfe]),
                allowedCredentialIDs: []
            )
        ])
        #expect(fixture.api.lastPasskeyCredentialJson == PasskeyTestData.credentialJson)
        #expect(fixture.api.lastPasskeyChallengeId == "decaf")
        #expect(fixture.api.lastPasskeySecureToken == "secure-token")
        #expect(fixture.api.lastPasskeyCaptchaSolution == "")
        #expect(fixture.sessionManager.completedAuthenticationModes == [.passkey])
        #expect(fixture.router.routeToMainViewCount == 1)
        #expect(fixture.viewModel.failedState == nil)
        #expect(fixture.viewModel.showLoadingView == false)
    }

    @Test("Dismissing the passkey sheet shows no error and makes no login call")
    func cancelledSheetIsSilent() async {
        let fixture = PasskeyLoginFixture(passkeyResult: .success(.cancelled))

        fixture.viewModel.passkeyButtonTapped()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["authTokenLogin", "passkeyLoginOptions"])
        #expect(fixture.viewModel.failedState == nil)
        #expect(fixture.viewModel.showLoadingView == false)
        #expect(fixture.sessionManager.completedAuthenticationModes.isEmpty)
        #expect(fixture.router.routeToMainViewCount == 0)
    }

    @Test("A 702 from the passkey login shows the server's message")
    func rejectedPasskeyShowsServerMessage() async {
        let fixture = PasskeyLoginFixture()
        fixture.api.passkeyError = PasskeyTestData.apiError(code: 702, message: "Could not log in with provided credentials")

        fixture.viewModel.passkeyButtonTapped()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.viewModel.failedState == .api("Could not log in with provided credentials"))
        #expect(fixture.viewModel.showLoadingView == false)
        #expect(fixture.viewModel.show2FAField == false)
        #expect(fixture.sessionManager.completedAuthenticationModes.isEmpty)
        #expect(fixture.router.routeToMainViewCount == 0)
    }

    @Test("A captcha is solved before the passkey sheet opens, and its solution goes with the login")
    func captchaComesBeforeThePasskeySheet() async {
        let fixture = PasskeyLoginFixture(tokenResponse: PasskeyTestData.tokenResponse(withCaptcha: true))

        fixture.viewModel.passkeyButtonTapped()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.viewModel.showCaptchaPopup)
        #expect(fixture.viewModel.showLoadingView == false)
        #expect(fixture.api.passkeyCalls == ["authTokenLogin"])
        #expect(await fixture.passkeys.assertionRequests.isEmpty)

        fixture.viewModel.submitCaptcha(captchaSolution: 42, trailX: [1, 2], trailY: [3, 4])
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.viewModel.showCaptchaPopup == false)
        #expect(fixture.api.passkeyCalls == ["authTokenLogin", "passkeyLoginOptions", "loginWithPasskey"])
        #expect(await fixture.passkeys.assertionRequests.count == 1)
        #expect(fixture.api.lastPasskeyCaptchaSolution == "42")
        #expect(fixture.api.lastPasskeySecureToken == "secure-token")
        #expect(fixture.router.routeToMainViewCount == 1)
    }

    @Test("A refused captcha (708) gets a new captcha and the same assertion again: one sheet")
    func refusedCaptchaRetriesWithTheSameAssertion() async {
        let fixture = PasskeyLoginFixture(tokenResponse: PasskeyTestData.tokenResponse(withCaptcha: true))
        fixture.api.passkeyErrorQueue = [PasskeyTestData.apiError(code: 708, message: "Invalid captcha")]

        fixture.viewModel.passkeyButtonTapped()
        await fixture.viewModel.passkeyTask?.value
        fixture.viewModel.submitCaptcha(captchaSolution: 10, trailX: [], trailY: [])
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["authTokenLogin", "passkeyLoginOptions", "loginWithPasskey", "authTokenLogin"])
        #expect(fixture.viewModel.showCaptchaPopup)
        #expect(fixture.viewModel.showLoadingView == false)
        // No error behind a captcha the user has not attempted yet.
        #expect(fixture.viewModel.failedState == nil)
        #expect(fixture.router.routeToMainViewCount == 0)

        fixture.viewModel.submitCaptcha(captchaSolution: 20, trailX: [], trailY: [])
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == [
            "authTokenLogin", "passkeyLoginOptions", "loginWithPasskey", "authTokenLogin", "loginWithPasskey"
        ])
        #expect(await fixture.passkeys.assertionRequests.count == 1)
        #expect(fixture.api.lastPasskeyCredentialJson == PasskeyTestData.credentialJson)
        #expect(fixture.api.lastPasskeyChallengeId == "decaf")
        #expect(fixture.api.lastPasskeyCaptchaSolution == "20")
        #expect(fixture.sessionManager.completedAuthenticationModes == [.passkey])
        #expect(fixture.router.routeToMainViewCount == 1)
    }

    @Test("A token that expired behind a slow sheet (708, no captcha) is replaced and the same assertion sent again")
    func expiredTokenIsReplacedWithoutASecondSheet() async {
        let fixture = PasskeyLoginFixture()
        fixture.api.passkeyErrorQueue = [PasskeyTestData.apiError(code: 708, message: "Invalid captcha")]

        fixture.viewModel.passkeyButtonTapped()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == [
            "authTokenLogin", "passkeyLoginOptions", "loginWithPasskey", "authTokenLogin", "loginWithPasskey"
        ])
        #expect(await fixture.passkeys.assertionRequests.count == 1)
        #expect(fixture.api.lastPasskeyCredentialJson == PasskeyTestData.credentialJson)
        #expect(fixture.api.lastPasskeyChallengeId == "decaf")
        #expect(fixture.viewModel.showCaptchaPopup == false)
        #expect(fixture.viewModel.failedState == nil)
        #expect(fixture.sessionManager.completedAuthenticationModes == [.passkey])
        #expect(fixture.router.routeToMainViewCount == 1)
    }

    @Test("At most two new tokens are fetched for one tap; then the server's message is shown")
    func tokenRefreshesAreBounded() async {
        let fixture = PasskeyLoginFixture()
        fixture.api.passkeyError = PasskeyTestData.apiError(code: 708, message: "Invalid captcha")

        fixture.viewModel.passkeyButtonTapped()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == [
            "authTokenLogin", "passkeyLoginOptions", "loginWithPasskey",
            "authTokenLogin", "loginWithPasskey",
            "authTokenLogin", "loginWithPasskey"
        ])
        #expect(await fixture.passkeys.assertionRequests.count == 1)
        #expect(fixture.viewModel.failedState == .api("Invalid captcha"))
        #expect(fixture.viewModel.showLoadingView == false)
        #expect(fixture.router.routeToMainViewCount == 0)

        // A new tap starts with a fresh allowance.
        fixture.viewModel.passkeyButtonTapped()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls.count == 14)
        #expect(await fixture.passkeys.assertionRequests.count == 2)
    }

    @Test("A kept assertion refused (702) within the challenge lifetime shows the error and does not start over")
    func refusedFreshAssertionDoesNotRestart() async {
        let fixture = PasskeyLoginFixture(tokenResponse: PasskeyTestData.tokenResponse(withCaptcha: true))
        fixture.api.passkeyErrorQueue = [
            PasskeyTestData.apiError(code: 708, message: "Invalid captcha"),
            PasskeyTestData.apiError(code: 702, message: "Could not log in")
        ]

        fixture.viewModel.passkeyButtonTapped()
        await fixture.viewModel.passkeyTask?.value
        fixture.viewModel.submitCaptcha(captchaSolution: 10, trailX: [], trailY: [])
        await fixture.viewModel.passkeyTask?.value
        fixture.clock.now += 60
        fixture.viewModel.submitCaptcha(captchaSolution: 20, trailX: [], trailY: [])
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == [
            "authTokenLogin", "passkeyLoginOptions", "loginWithPasskey", "authTokenLogin", "loginWithPasskey"
        ])
        #expect(await fixture.passkeys.assertionRequests.count == 1)
        #expect(fixture.viewModel.failedState == .api("Could not log in"))
        #expect(fixture.viewModel.showCaptchaPopup == false)
        #expect(fixture.viewModel.showLoadingView == false)
    }

    @Test("A kept assertion that outlived its challenge restarts the login once: restart, captcha, 708, 702 ends in the error")
    func expiredAssertionRestartsOnlyOnce() async {
        let fixture = PasskeyLoginFixture(tokenResponse: PasskeyTestData.tokenResponse(withCaptcha: true))
        fixture.api.passkeyErrorQueue = [
            PasskeyTestData.apiError(code: 708, message: "Invalid captcha"),
            PasskeyTestData.apiError(code: 702, message: "Could not log in"),
            PasskeyTestData.apiError(code: 708, message: "Invalid captcha"),
            PasskeyTestData.apiError(code: 702, message: "Could not log in")
        ]

        fixture.viewModel.passkeyButtonTapped()
        await fixture.viewModel.passkeyTask?.value
        fixture.viewModel.submitCaptcha(captchaSolution: 10, trailX: [], trailY: [])
        await fixture.viewModel.passkeyTask?.value
        // The second captcha takes longer than the challenge lives.
        fixture.clock.now += 6 * 60
        fixture.viewModel.submitCaptcha(captchaSolution: 20, trailX: [], trailY: [])
        await fixture.viewModel.passkeyTask?.value

        // Restarted from the token: a new captcha, no error shown, still one sheet so far.
        #expect(fixture.api.passkeyCalls == [
            "authTokenLogin", "passkeyLoginOptions", "loginWithPasskey",
            "authTokenLogin", "loginWithPasskey",
            "authTokenLogin"
        ])
        #expect(fixture.viewModel.showCaptchaPopup)
        #expect(fixture.viewModel.failedState == nil)
        #expect(await fixture.passkeys.assertionRequests.count == 1)

        // Captcha: the restart asks for a new assertion, which meets a 708.
        fixture.viewModel.submitCaptcha(captchaSolution: 30, trailX: [], trailY: [])
        await fixture.viewModel.passkeyTask?.value

        #expect(await fixture.passkeys.assertionRequests.count == 2)
        #expect(fixture.viewModel.showCaptchaPopup)

        // That assertion expires too and is refused: no second restart, the error is shown.
        fixture.clock.now += 6 * 60
        fixture.viewModel.submitCaptcha(captchaSolution: 40, trailX: [], trailY: [])
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == [
            "authTokenLogin", "passkeyLoginOptions", "loginWithPasskey",
            "authTokenLogin", "loginWithPasskey",
            "authTokenLogin", "passkeyLoginOptions", "loginWithPasskey",
            "authTokenLogin", "loginWithPasskey"
        ])
        #expect(await fixture.passkeys.assertionRequests.count == 2)
        #expect(fixture.viewModel.failedState == .api("Could not log in"))
        #expect(fixture.viewModel.showCaptchaPopup == false)
        #expect(fixture.router.routeToMainViewCount == 0)
    }

    @Test("A failing passkey sheet shows the passkey error and makes no login call")
    func failedSheetShowsPasskeyError() async {
        let fixture = PasskeyLoginFixture(passkeyResult: .failure(.failed("The operation couldn't be completed.")))

        fixture.viewModel.passkeyButtonTapped()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["authTokenLogin", "passkeyLoginOptions"])
        #expect(fixture.viewModel.failedState == .api(TextsAsset.Passkey.requestFailed))
        #expect(fixture.viewModel.showLoadingView == false)
    }

    @Test("Options the platform cannot use stop the login before the sheet")
    func invalidOptionsStopBeforeTheSheet() async throws {
        let fixture = PasskeyLoginFixture()
        fixture.api.mockPasskeyLoginOptions = try PasskeyTestData.loginOptions(challenge: "***")

        fixture.viewModel.passkeyButtonTapped()
        await fixture.viewModel.passkeyTask?.value

        #expect(await fixture.passkeys.assertionRequests.isEmpty)
        #expect(fixture.api.passkeyCalls == ["authTokenLogin", "passkeyLoginOptions"])
        #expect(fixture.viewModel.failedState == .api(TextsAsset.Passkey.requestFailed))
    }
}

// MARK: - Sign up

@Suite("Passkey sign-up")
@MainActor
struct PasskeySignUpTests {

    @Test("An anonymous passkey sign-up sends no username, email or referral")
    func anonymousSignUpSendsNoUsername() async {
        let fixture = PasskeySignUpFixture()
        fixture.viewModel.selectedTab = .hashed
        fixture.viewModel.voucherCode = "VOUCHER"
        // Left over from the Standard tab: must not leak into an anonymous account.
        fixture.viewModel.username = "wind_user"
        fixture.viewModel.email = "user@example.com"
        fixture.viewModel.referralUsername = "friend"

        fixture.viewModel.anonymousPasskeySignUpTapped()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["authTokenSignup", "passkeyRegisterOptions", "signupWithPasskey"])
        #expect(fixture.api.lastAuthTokenUsername == "")
        #expect(fixture.api.lastPasskeyRegisterUsername == "")
        #expect(fixture.api.lastPasskeySignupEmail == "")
        #expect(fixture.api.lastPasskeySignupReferringUsername == "")
        #expect(fixture.api.lastPasskeySignupVoucherCode == "VOUCHER")
        #expect(fixture.api.lastPasskeyCredentialJson == PasskeyTestData.credentialJson)
        #expect(fixture.api.lastPasskeyChallengeId == "c0ffee")
        #expect(fixture.api.signupCalled == false)
        #expect(fixture.sessionManager.completedAuthenticationModes == [.passkeySignup])
        #expect(fixture.router.routeToMainViewCount == 1)
        #expect(fixture.viewModel.failedState == .none)
    }

    @Test("A named passkey sign-up sends the chosen username to the options call and no password")
    func namedSignUpSendsChosenUsername() async {
        let fixture = PasskeySignUpFixture()
        fixture.viewModel.username = "wind_user"
        fixture.viewModel.email = "user@example.com"
        fixture.viewModel.voucherCode = "VOUCHER"
        fixture.viewModel.referralUsername = "friend"

        #expect(fixture.viewModel.isPasskeySignUpEnabled)
        #expect(fixture.viewModel.isContinueButtonEnabled == false)

        fixture.viewModel.passkeySignUpTapped(ignoreEmailCheck: false)
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["authTokenSignup", "passkeyRegisterOptions", "signupWithPasskey"])
        #expect(fixture.api.lastAuthTokenUsername == "wind_user")
        #expect(fixture.api.lastPasskeyRegisterUsername == "wind_user")
        #expect(await fixture.passkeys.registrationRequests == [
            PasskeyRegistrationRequest(
                relyingPartyIdentifier: "windscribe.com",
                challenge: Data([0xfb, 0xff, 0xfe]),
                userName: "wind_user",
                userID: Data([0x01, 0x02, 0x03, 0x04]),
                excludedCredentialIDs: []
            )
        ])
        #expect(fixture.api.lastPasskeySignupEmail == "user@example.com")
        #expect(fixture.api.lastPasskeySignupReferringUsername == "friend")
        #expect(fixture.api.lastPasskeySignupVoucherCode == "VOUCHER")
        #expect(fixture.api.signupCalled == false)
        #expect(fixture.viewModel.password.isEmpty)
        #expect(fixture.viewModel.confirmPassword.isEmpty)
        #expect(fixture.sessionManager.completedAuthenticationModes == [.passkeySignup])
        #expect(fixture.router.routeToMainViewCount == 1)
    }

    @Test("Without an email the warning comes first, and continuing resumes the passkey sign-up")
    func emailWarningContinuesIntoPasskeySignUp() async {
        let fixture = PasskeySignUpFixture()
        fixture.viewModel.username = "wind_user"

        fixture.viewModel.passkeySignUpTapped(ignoreEmailCheck: false)

        #expect(fixture.viewModel.showEmailWarning)
        #expect(fixture.viewModel.passkeyTask == nil)
        #expect(fixture.api.passkeyCalls.isEmpty)

        fixture.viewModel.continueWithoutEmail()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["authTokenSignup", "passkeyRegisterOptions", "signupWithPasskey"])
        #expect(fixture.api.lastPasskeySignupEmail == "")
        #expect(fixture.api.signupCalled == false)
    }

    @Test("An invalid username is refused before any request")
    func invalidUsernameIsRefused() {
        let fixture = PasskeySignUpFixture()
        fixture.viewModel.username = "wind user!"

        fixture.viewModel.passkeySignUpTapped(ignoreEmailCheck: true)

        #expect(fixture.viewModel.failedState == .username(TextsAsset.usernameValidationError))
        #expect(fixture.viewModel.passkeyTask == nil)
        #expect(fixture.api.passkeyCalls.isEmpty)
    }

    @Test("Dismissing the passkey sheet shows no error and creates no account")
    func cancelledSheetIsSilent() async {
        let fixture = PasskeySignUpFixture(passkeyResult: .success(.cancelled))
        fixture.viewModel.username = "wind_user"

        fixture.viewModel.passkeySignUpTapped(ignoreEmailCheck: true)
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["authTokenSignup", "passkeyRegisterOptions"])
        #expect(fixture.viewModel.failedState == .none)
        #expect(fixture.viewModel.showLoadingView == false)
        #expect(fixture.sessionManager.completedAuthenticationModes.isEmpty)
        #expect(fixture.router.routeToMainViewCount == 0)
    }

    @Test("A taken username is reported on the username field")
    func takenUsernameIsReported() async {
        let fixture = PasskeySignUpFixture()
        fixture.api.passkeyError = Errors.userExists
        fixture.viewModel.username = "wind_user"

        fixture.viewModel.passkeySignUpTapped(ignoreEmailCheck: true)
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.viewModel.failedState == .username(TextsAsset.usernameIsTaken))
        #expect(fixture.viewModel.showLoadingView == false)
        #expect(fixture.router.routeToMainViewCount == 0)
    }

    @Test("A passkey the server cannot verify shows the server's message")
    func unverifiedPasskeyShowsServerMessage() async {
        let fixture = PasskeySignUpFixture()
        fixture.api.passkeyError = PasskeyTestData.apiError(code: 1337, message: "Passkey could not be verified. Please try again.")
        fixture.viewModel.selectedTab = .hashed

        fixture.viewModel.anonymousPasskeySignUpTapped()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.viewModel.failedState == .api("Passkey could not be verified. Please try again."))
        #expect(fixture.sessionManager.completedAuthenticationModes.isEmpty)
    }

    @Test("A captcha is solved before the passkey sheet opens, and its solution goes with the signup")
    func captchaComesBeforeThePasskeySheet() async {
        let fixture = PasskeySignUpFixture(tokenResponse: PasskeyTestData.tokenResponse(withCaptcha: true))
        fixture.viewModel.username = "wind_user"

        fixture.viewModel.passkeySignUpTapped(ignoreEmailCheck: true)
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.viewModel.showCaptchaPopup)
        #expect(fixture.api.passkeyCalls == ["authTokenSignup"])
        #expect(await fixture.passkeys.registrationRequests.isEmpty)

        fixture.viewModel.submitCaptcha(captchaSolution: 17, trailX: [1], trailY: [2])
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["authTokenSignup", "passkeyRegisterOptions", "signupWithPasskey"])
        #expect(await fixture.passkeys.registrationRequests.count == 1)
        #expect(fixture.api.lastPasskeyRegisterUsername == "wind_user")
        #expect(fixture.api.lastPasskeyCaptchaSolution == "17")
        #expect(fixture.api.signupCalled == false)
        #expect(fixture.router.routeToMainViewCount == 1)
    }

    @Test("A refused captcha (708) gets a new captcha and the same passkey again: one sheet")
    func refusedCaptchaRetriesWithTheSamePasskey() async {
        let fixture = PasskeySignUpFixture(tokenResponse: PasskeyTestData.tokenResponse(withCaptcha: true))
        fixture.api.passkeyErrorQueue = [PasskeyTestData.apiError(code: 708, message: "Invalid captcha")]
        fixture.viewModel.username = "wind_user"

        fixture.viewModel.passkeySignUpTapped(ignoreEmailCheck: true)
        await fixture.viewModel.passkeyTask?.value
        fixture.viewModel.submitCaptcha(captchaSolution: 10, trailX: [], trailY: [])
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["authTokenSignup", "passkeyRegisterOptions", "signupWithPasskey", "authTokenSignup"])
        #expect(fixture.viewModel.showCaptchaPopup)
        // No error behind a captcha the user has not attempted yet.
        #expect(fixture.viewModel.failedState == .none)

        fixture.viewModel.submitCaptcha(captchaSolution: 20, trailX: [], trailY: [])
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == [
            "authTokenSignup", "passkeyRegisterOptions", "signupWithPasskey", "authTokenSignup", "signupWithPasskey"
        ])
        #expect(await fixture.passkeys.registrationRequests.count == 1)
        #expect(fixture.api.lastPasskeyCredentialJson == PasskeyTestData.credentialJson)
        #expect(fixture.api.lastPasskeyChallengeId == "c0ffee")
        #expect(fixture.api.lastPasskeyCaptchaSolution == "20")
        #expect(fixture.sessionManager.completedAuthenticationModes == [.passkeySignup])
        #expect(fixture.router.routeToMainViewCount == 1)
    }

    @Test("A kept passkey refused (1337) after a captcha retry shows the error; no second passkey is created")
    func refusedKeptPasskeyNeverCreatesAnotherPasskey() async {
        let fixture = PasskeySignUpFixture(tokenResponse: PasskeyTestData.tokenResponse(withCaptcha: true))
        fixture.api.passkeyErrorQueue = [
            PasskeyTestData.apiError(code: 708, message: "Invalid captcha"),
            PasskeyTestData.apiError(code: 1337, message: "Passkey could not be verified. Please try again.")
        ]
        fixture.viewModel.selectedTab = .hashed

        fixture.viewModel.anonymousPasskeySignUpTapped()
        await fixture.viewModel.passkeyTask?.value
        fixture.viewModel.submitCaptcha(captchaSolution: 10, trailX: [], trailY: [])
        await fixture.viewModel.passkeyTask?.value
        fixture.viewModel.submitCaptcha(captchaSolution: 20, trailX: [], trailY: [])
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == [
            "authTokenSignup", "passkeyRegisterOptions", "signupWithPasskey", "authTokenSignup", "signupWithPasskey"
        ])
        #expect(await fixture.passkeys.registrationRequests.count == 1)
        #expect(fixture.viewModel.failedState == .api("Passkey could not be verified. Please try again."))
        #expect(fixture.viewModel.showCaptchaPopup == false)
        #expect(fixture.viewModel.showLoadingView == false)
        #expect(fixture.router.routeToMainViewCount == 0)
    }

    @Test("A token that expired behind a slow sheet (708, no captcha) is replaced and the same passkey sent again")
    func expiredTokenIsReplacedWithoutASecondSheet() async {
        let fixture = PasskeySignUpFixture()
        fixture.api.passkeyErrorQueue = [PasskeyTestData.apiError(code: 708, message: "Invalid captcha")]
        fixture.viewModel.username = "wind_user"

        fixture.viewModel.passkeySignUpTapped(ignoreEmailCheck: true)
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == [
            "authTokenSignup", "passkeyRegisterOptions", "signupWithPasskey", "authTokenSignup", "signupWithPasskey"
        ])
        #expect(await fixture.passkeys.registrationRequests.count == 1)
        #expect(fixture.api.lastPasskeyChallengeId == "c0ffee")
        #expect(fixture.viewModel.failedState == .none)
        #expect(fixture.router.routeToMainViewCount == 1)
    }

    @Test("At most two new tokens are fetched for one tap; then the server's message is shown")
    func tokenRefreshesAreBounded() async {
        let fixture = PasskeySignUpFixture()
        fixture.api.passkeyError = PasskeyTestData.apiError(code: 708, message: "Invalid captcha")
        fixture.viewModel.username = "wind_user"

        fixture.viewModel.passkeySignUpTapped(ignoreEmailCheck: true)
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls.filter { $0 == "authTokenSignup" }.count == 3)
        #expect(fixture.api.passkeyCalls.filter { $0 == "signupWithPasskey" }.count == 3)
        #expect(await fixture.passkeys.registrationRequests.count == 1)
        #expect(fixture.viewModel.failedState == .api("Invalid captcha"))
        #expect(fixture.viewModel.showLoadingView == false)
    }
}

// MARK: - System sheets

@Suite("Passkey manager")
@MainActor
struct PasskeyManagerTests {
    @Test("Without a window a request fails at once, and the next request can still start")
    func noWindowFailsFast() async {
        let manager = PasskeyManager(logger: MockLogger(), anchorProvider: { nil })
        let registration = PasskeyRegistrationRequest(
            relyingPartyIdentifier: "windscribe.com",
            challenge: Data([1]),
            userName: "wind_user",
            userID: Data([2]),
            excludedCredentialIDs: []
        )
        let assertion = PasskeyAssertionRequest(
            relyingPartyIdentifier: "windscribe.com",
            challenge: Data([1]),
            allowedCredentialIDs: []
        )

        await #expect(throws: PasskeyError.noPresentationAnchor) {
            try await manager.register(registration)
        }
        // Not `requestInProgress`-style blocking: the failed request left nothing behind.
        await #expect(throws: PasskeyError.noPresentationAnchor) {
            try await manager.authenticate(assertion)
        }
    }
}

// MARK: - Fixtures

@MainActor
private struct PasskeyLoginFixture {
    let api = MockAPIManager()
    let sessionManager = MockSessionManager()
    let router = PasskeyTestRouter()
    let clock = PasskeyTestClock()
    let passkeys: MockPasskeyAuthenticating
    let viewModel: LoginScreenViewModel

    init(
        passkeyResult: Result<PasskeyOutcome, PasskeyError> = .success(.credential(PasskeyTestData.credentialJson)),
        tokenResponse: AuthTokenResponse = PasskeyTestData.tokenResponse(withCaptcha: false)
    ) {
        api.mockAuthTokenResponse = tokenResponse
        api.mockPasskeyLoginOptions = try? PasskeyTestData.loginOptions()
        api.mockSession = PasskeyTestData.session()
        passkeys = MockPasskeyAuthenticating(result: passkeyResult)
        viewModel = LoginScreenViewModel(
            loginAuthenticating: LegacyLoginAuthenticator(
                apiManager: api,
                sessionManager: sessionManager,
                userSessionRepository: MockUserSessionRepository(),
                preferences: MockPreferences(),
                wifiManager: MockWifiManager(),
                hashAuthManager: MockHashAuthManager()
            ),
            passkeyAuthenticating: passkeys,
            userDataProviding: PasskeyTestUserData(),
            emergencyConnecting: PasskeyTestEmergencyConnect(),
            protocolManaging: PasskeyTestProtocolManager(),
            connectivityObserving: PasskeyTestConnectivity(),
            logger: PasskeyTestLogger(),
            mainRouting: router,
            now: { [clock] in clock.now }
        )
    }
}

@MainActor
private struct PasskeySignUpFixture {
    let api = MockAPIManager()
    let sessionManager = MockSessionManager()
    let router = PasskeyTestRouter()
    let passkeys: MockPasskeyAuthenticating
    let viewModel: SignUpScreenViewModel

    init(
        passkeyResult: Result<PasskeyOutcome, PasskeyError> = .success(.credential(PasskeyTestData.credentialJson)),
        tokenResponse: AuthTokenResponse = PasskeyTestData.tokenResponse(withCaptcha: false)
    ) {
        api.mockAuthTokenResponse = tokenResponse
        api.mockPasskeyRegisterOptions = try? PasskeyTestData.registerOptions()
        api.mockSession = PasskeyTestData.session()
        passkeys = MockPasskeyAuthenticating(result: passkeyResult)
        viewModel = SignUpScreenViewModel(
            claimGhostAccount: false,
            signUpAuthenticating: LegacySignUpAuthenticator(
                apiManager: api,
                sessionManager: sessionManager,
                userSessionRepository: MockUserSessionRepository(),
                preferences: MockPreferences(),
                hashAuthManager: MockHashAuthManager()
            ),
            passkeyAuthenticating: passkeys,
            userDataProviding: PasskeyTestUserData(),
            emergencyConnecting: PasskeyTestEmergencyConnect(),
            protocolManaging: PasskeyTestProtocolManager(),
            connectivityObserving: PasskeyTestConnectivity(),
            logger: PasskeyTestLogger(),
            mainRouting: router
        )
    }
}

enum PasskeyTestData {
    static let credentialJson = #"{"id":"-_8","rawId":"-_8","response":{},"type":"public-key"}"#

    /// A 1x1 PNG: the captcha popup decodes its images.
    private static let pixel = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=="

    static func tokenResponse(withCaptcha: Bool) -> AuthTokenResponse {
        let captcha = withCaptcha ? #","captcha":{"background":"\#(pixel)","slider":"\#(pixel)","top":12}"# : ""
        let json = """
        {"data":{"success":1,"token":"secure-token","expires_at":1795000000,"token_id":"token-id",\
        "access_level":1,"algorithm":"HS256","version":"1","request_id":"request-id",\
        "entropy":{"e":"e","s":"s"}\(captcha)}}
        """
        return try! JSONDecoder().decode(AuthTokenResponse.self, from: Data(json.utf8))
    }

    static func loginOptions(challenge: String = "-__-") throws -> PasskeyLoginOptions {
        let json = """
        {"data":{"challenge_id":"decaf","options":{"challenge":"\(challenge)","rpId":"windscribe.com",\
        "timeout":300000,"userVerification":"required","allowCredentials":[]}}}
        """
        return try JSONDecoder().decode(PasskeyLoginOptions.self, from: Data(json.utf8))
    }

    static func registerOptions() throws -> PasskeyRegisterOptions {
        let json = """
        {"data":{"challenge_id":"c0ffee","username":"wind_user","options":{\
        "rp":{"id":"windscribe.com","name":"Windscribe"},\
        "user":{"id":"AQIDBA","name":"wind_user","displayName":"wind_user"},\
        "challenge":"-__-","pubKeyCredParams":[{"type":"public-key","alg":-7}],"timeout":300000,\
        "attestation":"none",\
        "authenticatorSelection":{"residentKey":"required","requireResidentKey":true,"userVerification":"required"},\
        "excludeCredentials":[]}}}
        """
        return try JSONDecoder().decode(PasskeyRegisterOptions.self, from: Data(json.utf8))
    }

    static func apiError(code: Int, message: String) -> Errors {
        Errors.apiError(APIError(data: [
            APIParameters.Errors.errorCode: code,
            APIParameters.Errors.errorMessage: message
        ]))
    }

    static func session(username: String = "wind_user") -> SessionModel {
        SessionModel(
            sessionAuthHash: "hash",
            username: username,
            userId: "1",
            email: "",
            emailStatus: false,
            trafficUsed: 0,
            trafficMax: 10,
            status: 1,
            billingPlanId: 0,
            isPremium: false,
            premiumExpiryDate: "",
            regDate: 0,
            lastReset: "",
            locRev: 0,
            locHash: "",
            amneziawgConfigId: "",
            alc: [],
            sipCount: []
        )
    }
}

// MARK: - Mocks

/// Stands in for the system passkey sheets and records what they were asked for.
actor MockPasskeyAuthenticating: PasskeyAuthenticating {
    private let result: Result<PasskeyOutcome, PasskeyError>
    /// The sheet ("register" / "authenticate") during which the calling task is cancelled, as
    /// when the screen that started it goes away while the sheet is up.
    private let cancelsCallerDuring: String?
    private(set) var registrationRequests: [PasskeyRegistrationRequest] = []
    private(set) var assertionRequests: [PasskeyAssertionRequest] = []
    /// "register" / "authenticate", in the order the sheets were asked for.
    private(set) var requestOrder: [String] = []

    init(result: Result<PasskeyOutcome, PasskeyError>, cancelsCallerDuring: String? = nil) {
        self.result = result
        self.cancelsCallerDuring = cancelsCallerDuring
    }

    private func sheetIsUp(_ sheet: String) {
        requestOrder.append(sheet)
        if cancelsCallerDuring == sheet {
            withUnsafeCurrentTask { $0?.cancel() }
        }
    }

    func register(_ request: PasskeyRegistrationRequest) async throws -> PasskeyOutcome {
        registrationRequests.append(request)
        sheetIsUp("register")
        return try result.get()
    }

    func authenticate(_ request: PasskeyAssertionRequest) async throws -> PasskeyOutcome {
        assertionRequests.append(request)
        sheetIsUp("authenticate")
        return try result.get()
    }
}

/// A clock a test moves by hand.
@MainActor
private final class PasskeyTestClock {
    var now = Date(timeIntervalSince1970: 1_795_000_000)
}

private final class PasskeyTestRouter: MainRouting, @unchecked Sendable {
    @MainActor private(set) var routeToMainViewCount = 0

    @MainActor func routeToMainView() {
        routeToMainViewCount += 1
    }

    @MainActor func restrictiveNetworkView() -> AnyView {
        AnyView(EmptyView())
    }
}

private struct PasskeyTestUserData: UserDataProviding {
    func prepareUserData() async throws {}
}

private struct PasskeyTestEmergencyConnect: EmergencyConnecting {
    func getConfig() async -> [OpenVPNConnectionInfo] { [] }
    func connect(configInfo: OpenVPNConnectionInfo) async throws {}
    func disconnect() async throws {}
    func isConnected() -> Bool { false }
    func cleanEmergencyConfigs() {}
    func checkEmergencyConnectCleaning() async -> Bool { false }
}

private struct PasskeyTestProtocolManager: ProtocolManaging {
    func refreshProtocols(shouldReset: Bool, shouldReconnect: Bool) async {}
}

private struct PasskeyTestConnectivity: ConnectivityObserving {
    var currentNetwork: AppNetwork { AppNetwork(.connected) }
    var networkUpdates: AsyncStream<AppNetwork> { AsyncStream { $0.finish() } }
}

struct PasskeyTestLogger: LogStoring {
    func logI(_ tag: String, _ message: String) {}
    func logE(_ tag: String, _ message: String) {}
    func logD(_ tag: String, _ message: String) {}
    func getLogData() async throws -> String { "" }
    func getLogData(for _: LogExportPurpose) async throws -> String { "" }
    func clearLogs() async throws {}
}
