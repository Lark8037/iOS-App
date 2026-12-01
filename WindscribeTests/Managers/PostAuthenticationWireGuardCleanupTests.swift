//
//  PostAuthenticationWireGuardCleanupTests.swift
//  WindscribeTests
//
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Combine
import Foundation
import Testing
import UIKit
@testable import Windscribe

@Suite("Post-authentication WireGuard cleanup")
@MainActor
struct PostAuthenticationWireGuardCleanupTests {

    // MARK: - SessionManager

    @Test("Completing authentication clears WireGuard material and stores the session",
          arguments: [AuthenticationMode.credentials, .signup, .ghostSignup, .passkey, .passkeySignup])
    func completeAuthenticationClearsMaterial(mode: AuthenticationMode) async {
        let fixture = SessionFixture()
        fixture.seedRegisteredWireGuardMaterial()

        await fixture.sessionManager.completeAuthentication(session: makeSession(), mode: mode)

        #expect(fixture.wgCredentials.getExistingPrivateKey() == nil)
        #expect(fixture.wgCredentials.initialized() == false)
        #expect(fixture.userSessionRepository.lastUpdateSession?.username == "windscribe")
        #expect(fixture.logger.infoMessages.contains("stage=auth_cleanup.requested mode=\(mode.rawValue)"))
        #expect(fixture.logger.infoMessages.contains("stage=auth_cleanup.result mode=\(mode.rawValue) result=success"))
    }

    @Test("Login-code authentication clears WireGuard material once")
    func loginCodeClearsMaterialOnce() async throws {
        let fixture = SessionFixture()
        fixture.seedRegisteredWireGuardMaterial()
        fixture.apiManager.mockSession = makeSession()

        try await fixture.sessionManager.login(auth: "login-code-auth")

        #expect(fixture.wgCredentials.getExistingPrivateKey() == nil)
        #expect(fixture.wgCredentials.initialized() == false)
        let requests = fixture.logger.infoMessages.filter { $0.contains("stage=auth_cleanup.requested") }
        #expect(requests == ["stage=auth_cleanup.requested mode=login_code"])
    }

    @Test("A routine session refresh keeps WireGuard material")
    func sessionRefreshKeepsMaterial() async throws {
        let fixture = SessionFixture()
        let privateKey = fixture.seedRegisteredWireGuardMaterial()
        fixture.apiManager.mockSession = makeSession()

        try await fixture.sessionManager.updateSession()

        #expect(fixture.wgCredentials.getExistingPrivateKey() == privateKey)
        #expect(fixture.wgCredentials.initialized())
        #expect(fixture.userSessionRepository.lastUpdateSession?.username == "windscribe")
        #expect(!fixture.logger.infoMessages.contains { $0.contains("stage=auth_cleanup") })
    }

    @Test("A failed private key deletion is logged as a cleanup failure")
    func failedKeyDeletionIsLogged() {
        let keychain = MockKeychainManager()
        let logger = MockLogger()
        let wgCredentials = WgCredentials(preferences: MockPreferences(), logger: logger, keychainManager: keychain)
        _ = wgCredentials.getPrivateKey()
        keychain.shouldThrowError = true

        wgCredentials.clearAfterAuthentication(mode: AuthenticationMode.credentials.rawValue)

        #expect(logger.errorMessages.contains(
            "stage=auth_cleanup.result mode=credentials result=failure reason=private_key_delete_failed"
        ))
        #expect(!logger.infoMessages.contains { $0.contains("stage=auth_cleanup.result") })
    }

    // MARK: - Authentication adapters

    @Test("Neo login completes through the session-layer authentication operation")
    func neoLoginUsesSessionOperation() async {
        let sessionManager = MockSessionManager()
        let authenticator = LegacyLoginAuthenticator(
            apiManager: MockAPIManager(),
            sessionManager: sessionManager,
            userSessionRepository: MockUserSessionRepository(),
            preferences: MockPreferences(),
            wifiManager: MockWifiManager(),
            hashAuthManager: MockHashAuthManager()
        )

        await authenticator.completeLogin(session: makeSession())

        #expect(sessionManager.completedAuthenticationModes == [.credentials])
        #expect(sessionManager.updateFromCalled == false)
    }

    @Test("Neo signup completes through the session-layer authentication operation")
    func neoSignupUsesSessionOperation() async {
        let sessionManager = MockSessionManager()
        let authenticator = LegacySignUpAuthenticator(
            apiManager: MockAPIManager(),
            sessionManager: sessionManager,
            userSessionRepository: MockUserSessionRepository(),
            preferences: MockPreferences(),
            hashAuthManager: MockHashAuthManager()
        )

        await authenticator.completeSignup(session: makeSession())

        #expect(sessionManager.completedAuthenticationModes == [.signup])
        #expect(sessionManager.updateFromCalled == false)
    }

    @Test("Neo passkey login completes through the session-layer authentication operation")
    func neoPasskeyLoginUsesSessionOperation() async {
        let sessionManager = MockSessionManager()
        let authenticator = LegacyLoginAuthenticator(
            apiManager: MockAPIManager(),
            sessionManager: sessionManager,
            userSessionRepository: MockUserSessionRepository(),
            preferences: MockPreferences(),
            wifiManager: MockWifiManager(),
            hashAuthManager: MockHashAuthManager()
        )

        await authenticator.completePasskeyLogin(session: makeSession())

        #expect(sessionManager.completedAuthenticationModes == [.passkey])
        #expect(sessionManager.updateFromCalled == false)
    }

    @Test("Neo passkey signup completes through the session-layer authentication operation")
    func neoPasskeySignupUsesSessionOperation() async {
        let sessionManager = MockSessionManager()
        let authenticator = LegacySignUpAuthenticator(
            apiManager: MockAPIManager(),
            sessionManager: sessionManager,
            userSessionRepository: MockUserSessionRepository(),
            preferences: MockPreferences(),
            hashAuthManager: MockHashAuthManager()
        )

        await authenticator.completePasskeySignup(session: makeSession())

        #expect(sessionManager.completedAuthenticationModes == [.passkeySignup])
        #expect(sessionManager.updateFromCalled == false)
    }

    // MARK: - Next WireGuard initialization

    @Test("The next WireGuard initialization after authentication registers a new local key")
    func nextInitializationRegistersNewKey() async throws {
        let preferences = MockPreferences()
        let logger = MockLogger()
        let wgCredentials = MockWgCredentials(preferences: preferences)
        let wireguardAPI = MockWireguardAPIManager()
        let ipManager = MockWireguardIPManager()
        let repository = WireguardConfigRepositoryImpl(
            apiCallManager: wireguardAPI,
            fileDatabase: MockFileDatabase(),
            wgCrendentials: wgCredentials,
            alertManager: MockAlertManager(),
            logger: logger,
            ipManager: ipManager,
            preferences: preferences
        )
        wireguardAPI.wgInitResponseToReturn = makeInitResponse(presharedKey: "before-auth")
        try await repository.getCredentials(request: WireguardConfigRequest(attemptId: "before-auth"))
        let publicKeyBefore = try #require(wireguardAPI.lastClientPublicKey)

        wgCredentials.clearAfterAuthentication(mode: AuthenticationMode.credentials.rawValue)
        wgCredentials.setNodeToConnect(
            serverEndPoint: "192.0.2.1",
            serverHostName: "test-server.example.com",
            serverPublicKey: "test-server-public-key",
            port: "443",
            ipv6: 0
        )
        wireguardAPI.wgInitResponseToReturn = makeInitResponse(presharedKey: "after-auth")
        try await repository.getCredentials(request: WireguardConfigRequest(attemptId: "after-auth"))

        #expect(wireguardAPI.wgConfigInitCallCount == 2)
        #expect(wireguardAPI.lastClientPublicKey != publicKeyBefore)
        #expect(wgCredentials.presharedKey == "after-auth")
        #expect(logger.infoMessages.contains {
            $0.contains("attempt_id=before-auth stage=wg_init.decision result=refresh reason=not_initialized local_key=new")
        })
        #expect(logger.infoMessages.contains {
            $0.contains("attempt_id=after-auth stage=wg_init.decision result=refresh reason=not_initialized local_key=new")
        })
    }

    // MARK: - Helpers

    private func makeInitResponse(presharedKey: String) -> DynamicWireGuardConfig {
        let response = DynamicWireGuardConfig()
        response.presharedKey = presharedKey
        response.allowedIPs = "0.0.0.0/0"
        response.hashedCIDR = ["10.64.0.0/16"]
        return response
    }

    private func makeSession() -> SessionModel {
        SessionModel(
            sessionAuthHash: "hash",
            username: "windscribe",
            userId: "1",
            email: "user@example.com",
            emailStatus: true,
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

@MainActor
private final class SessionFixture {
    let preferences = MockPreferences()
    let logger = MockLogger()
    let apiManager = MockAPIManager()
    let userSessionRepository = MockUserSessionRepository()
    let wgCredentials: WgCredentials
    let sessionManager: SessionManagerImpl

    init() {
        // No stored session: keeps the init-time session refresh from running.
        userSessionRepository.sessionAuth = nil
        wgCredentials = WgCredentials(preferences: preferences, logger: logger, keychainManager: MockKeychainManager())
        sessionManager = SessionManagerImpl(
            wgCredentials: wgCredentials,
            logger: logger,
            apiManager: apiManager,
            credentialsRepo: MockCredentialsRepository(),
            staticIPRepo: MockStaticIpRepository(),
            portmapRepo: MockPortMapRepository(),
            preferences: preferences,
            latencyRepo: MockLatencyRepository(),
            userSessionRepository: userSessionRepository,
            locationsManager: MockLocationsManager(),
            vpnStateRepository: MockVPNStateRepository(),
            vpnManager: MockVPNManager(),
            ssoManager: CleanupTestSSOManager(),
            antiCensorshipRepository: MockAntiCensorshipRepository(),
            locationListRepository: MockLocationListRepository(),
            customConfigRepository: MockCustomConfigRepository(),
            windowProvider: CleanupTestWindowProvider()
        )
    }

    @discardableResult
    func seedRegisteredWireGuardMaterial() -> String? {
        let privateKey = wgCredentials.getPrivateKey()
        let config = DynamicWireGuardConfig()
        config.presharedKey = "registered"
        config.allowedIPs = "0.0.0.0/0"
        config.hashedCIDR = ["10.64.0.0/16"]
        wgCredentials.saveInitResponse(config: config)
        return privateKey
    }
}

private final class CleanupTestSSOManager: LegacySSOManaging {
    func getSession() -> AnyPublisher<Void, Errors> {
        Empty().eraseToAnyPublisher()
    }

    func reauthenticate() -> AnyPublisher<String, Errors> {
        Empty().eraseToAnyPublisher()
    }

    func signOut() {}
}

private final class CleanupTestWindowProvider: WindowProvider {
    var mainWindow: UIWindow? { nil }
    var shortcutType: ShortcutType = .none
    var sceneWindow: UIWindow?
    var pendingURL: URL?
    var pendingActivityType: String?
}
