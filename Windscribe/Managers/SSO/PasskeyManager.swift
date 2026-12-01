//
//  PasskeyManager.swift
//  Windscribe
//
//  Created by Codescribe on 2026-11-24.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import AuthenticationServices
import UIKit

/// Runs the system passkey sheets and returns the credential as the JSON the API expects.
/// One sheet at a time: a new request ends the one before it as cancelled, so a request that
/// never reports back cannot block the next.
@available(iOS 16.0, *)
@MainActor
final class PasskeyManager: NSObject, PasskeyAuthenticating {
    private let logger: FileLogger
    private let anchorProvider: @MainActor @Sendable () -> ASPresentationAnchor?
    /// The window of the request in flight; the sheet is presented from it.
    private var anchor: ASPresentationAnchor?
    private var continuation: CheckedContinuation<PasskeyOutcome, Error>?
    // The controller does not retain itself while its sheet is up.
    private var controller: ASAuthorizationController?

    /// - Parameter anchorProvider: the window to present from; by default the key window of the
    ///   active scene.
    nonisolated init(
        logger: FileLogger,
        anchorProvider: @escaping @MainActor @Sendable () -> ASPresentationAnchor? = { PasskeyManager.keyWindow() }
    ) {
        self.logger = logger
        self.anchorProvider = anchorProvider
        super.init()
    }

    static func keyWindow() -> ASPresentationAnchor? {
        let scene = UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
        return scene?.windows.first { $0.isKeyWindow }
    }

    func register(_ request: PasskeyRegistrationRequest) async throws -> PasskeyOutcome {
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(
            relyingPartyIdentifier: request.relyingPartyIdentifier
        )
        let registration = provider.createCredentialRegistrationRequest(
            challenge: request.challenge,
            name: request.userName,
            userID: request.userID
        )
        registration.userVerificationPreference = .required
        if #available(iOS 17.4, *) {
            registration.excludedCredentials = request.excludedCredentialIDs.map {
                ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0)
            }
        }

        logger.logI("PasskeyManager", "Requesting passkey registration.")
        return try await perform(registration)
    }

    func authenticate(_ request: PasskeyAssertionRequest) async throws -> PasskeyOutcome {
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(
            relyingPartyIdentifier: request.relyingPartyIdentifier
        )
        let assertion = provider.createCredentialAssertionRequest(challenge: request.challenge)
        assertion.userVerificationPreference = .required
        assertion.allowedCredentials = request.allowedCredentialIDs.map {
            ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0)
        }

        logger.logI("PasskeyManager", "Requesting passkey assertion.")
        return try await perform(assertion)
    }

    private func perform(_ request: ASAuthorizationRequest) async throws -> PasskeyOutcome {
        // Without a window the system sheet cannot appear and may never report back: fail now.
        guard let anchor = anchorProvider() else {
            logger.logE("PasskeyManager", "No active window to present the passkey sheet from.")
            throw PasskeyError.noPresentationAnchor
        }

        if continuation != nil {
            logger.logI("PasskeyManager", "Ending the previous passkey request for a new one.")
            self.controller?.cancel()
            finish(.success(.cancelled))
        }
        self.anchor = anchor

        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        self.controller = controller

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            controller.performRequests()
        }
    }

    private func finish(_ result: Result<PasskeyOutcome, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        controller = nil
        anchor = nil
    }
}

@available(iOS 16.0, *)
extension PasskeyManager: ASAuthorizationControllerDelegate {
    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        // A request that was replaced may still report; its result belongs to nobody.
        guard controller === self.controller else { return }

        switch authorization.credential {
        case let credential as ASAuthorizationPlatformPublicKeyCredentialRegistration:
            guard let attestationObject = credential.rawAttestationObject else {
                logger.logE("PasskeyManager", "Passkey registration has no attestation object.")
                finish(.failure(PasskeyError.failed("Missing attestation object")))
                return
            }
            finish(.success(.credential(PasskeyCodec.registrationCredentialJSON(
                credentialID: credential.credentialID,
                rawClientDataJSON: credential.rawClientDataJSON,
                rawAttestationObject: attestationObject
            ))))
        case let credential as ASAuthorizationPlatformPublicKeyCredentialAssertion:
            let authenticatorData: Data? = credential.rawAuthenticatorData
            let signature: Data? = credential.signature
            let userID: Data? = credential.userID
            guard let authenticatorData, let signature, let userID else {
                logger.logE("PasskeyManager", "Passkey assertion is incomplete.")
                finish(.failure(PasskeyError.failed("Incomplete assertion")))
                return
            }
            finish(.success(.credential(PasskeyCodec.assertionCredentialJSON(
                credentialID: credential.credentialID,
                rawClientDataJSON: credential.rawClientDataJSON,
                rawAuthenticatorData: authenticatorData,
                signature: signature,
                userID: userID
            ))))
        default:
            logger.logE("PasskeyManager", "Unexpected credential type from the passkey sheet.")
            finish(.failure(PasskeyError.failed("Unexpected credential type")))
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        guard controller === self.controller else { return }

        if (error as? ASAuthorizationError)?.code == .canceled {
            logger.logI("PasskeyManager", "Passkey sheet dismissed.")
            finish(.success(.cancelled))
            return
        }

        logger.logE("PasskeyManager", "Passkey request failed: \(error.localizedDescription)")
        finish(.failure(PasskeyError.failed(error.localizedDescription)))
    }
}

@available(iOS 16.0, *)
extension PasskeyManager: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        // `perform` does not start a request without a window, so this is the fallback for a
        // window that went away in between.
        anchor ?? anchorProvider() ?? ASPresentationAnchor()
    }
}
