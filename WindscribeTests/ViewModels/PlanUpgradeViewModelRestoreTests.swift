//
//  PlanUpgradeViewModelRestoreTests.swift
//  WindscribeTests
//
//  Created by Andre Fonseca on 2026-10-17.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import StoreKit
import Testing
@testable import Windscribe

@MainActor
@Suite("Plan upgrade restore completion")
struct PlanUpgradeViewModelRestoreTests {

    @Test("Restore shows success when the refreshed account is Pro")
    func restoreSucceedsForProAccount() async {
        let fixture = Fixture(refreshedSession: Self.session(isPremium: true, billingPlanId: 0))

        fixture.viewModel.completeRestore()

        guard case let .success(isGhost) = await fixture.finalState() else {
            Issue.record("Expected success state")
            return
        }
        #expect(isGhost == false)
        #expect(fixture.sessionManager.updateSessionCalled)
    }

    @Test("Restore shows success for an unlimited Build-a-Plan account")
    func restoreSucceedsForUnlimitedAccount() async {
        let fixture = Fixture(refreshedSession: Self.session(isPremium: false, billingPlanId: -9))

        fixture.viewModel.completeRestore()

        guard case .success = await fixture.finalState() else {
            Issue.record("Expected success state")
            return
        }
    }

    @Test("Restore reports a failure when the refreshed account is still Free")
    func restoreFailsWhenAccountStaysFree() async {
        let fixture = Fixture(refreshedSession: Self.session(isPremium: false, billingPlanId: 0))

        fixture.viewModel.completeRestore()

        guard case let .error(message) = await fixture.finalState() else {
            Issue.record("Expected error state")
            return
        }
        #expect(message == TextsAsset.UpgradeView.planBenefitTransactionFailedRestoreTitle)
    }

    @Test("Restore reports a failure when the session cannot be refreshed")
    func restoreFailsWhenSessionRefreshFails() async {
        let fixture = Fixture(
            refreshedSession: Self.session(isPremium: true, billingPlanId: 0),
            sessionManager: FailingSessionManager())

        fixture.viewModel.completeRestore()

        guard case let .error(message) = await fixture.finalState() else {
            Issue.record("Expected error state")
            return
        }
        #expect(message == TextsAsset.UpgradeView.planBenefitTransactionFailedRestoreTitle)
    }

    @Test("Restore reports a failure when no session is available")
    func restoreFailsWithoutSession() async {
        let fixture = Fixture(refreshedSession: nil)

        fixture.viewModel.completeRestore()

        guard case .error = await fixture.finalState() else {
            Issue.record("Expected error state")
            return
        }
    }

    private static func session(isPremium: Bool, billingPlanId: Int) -> SessionModel {
        let session = MockSession()
        session.isPremium = isPremium
        session.billingPlanId = billingPlanId
        return SessionModel(from: session)
    }
}

// MARK: - Fixture

@MainActor
private struct Fixture {
    let viewModel: DefaultUpgradePlanViewModel
    let sessionManager: MockSessionManager

    init(refreshedSession: SessionModel?, sessionManager: MockSessionManager = MockSessionManager()) {
        let userSessionRepository = MockUserSessionRepository()
        userSessionRepository.sessionModel = refreshedSession
        self.sessionManager = sessionManager
        viewModel = DefaultUpgradePlanViewModel(
            alertManager: MockAlertManager(),
            apiManager: MockAPIManager(),
            upgradeRouter: UpgradeRouter(),
            sessionManager: sessionManager,
            preferences: MockPreferences(),
            inAppPurchaseManager: StubInAppPurchaseManager(),
            pushNotificationManager: MockPushNotificationManager(),
            mobilePlanRepository: StubMobilePlanRepository(),
            logger: MockLogger(),
            lookAndFeelRepository: MockLookAndFeelRepository(),
            userSessionRepository: userSessionRepository,
            receiptVerificationService: StubReceiptVerificationService())
    }

    func finalState() async -> PlanUpgradeState? {
        for _ in 0..<200 {
            if let state = viewModel.upgradeState.value {
                return state
            }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return nil
    }
}

// MARK: - Test doubles

private final class FailingSessionManager: MockSessionManager {
    override func updateSession(force: Bool) async throws {
        updateSessionCalled = true
        throw Errors.sessionIsInvalid
    }
}

private final class StubInAppPurchaseManager: InAppPurchaseManager {
    weak var delegate: InAppPurchaseManagerDelegate?

    func canMakePurchases() -> Bool { true }
    func purchase(windscribeInAppProduct: WindscribeInAppProduct) {}
    func restorePurchase() {}
    func fetchAvailableProducts(productIDs: [String]) {}
    func matchInAppPurchaseWithWindscribeData(transaction: SKPaymentTransaction) {}
}

private final class StubMobilePlanRepository: MobilePlanRepository {
    var mobilePlans: [MobilePlanModel] = []

    func getMobilePlans(promo: String?) async throws -> [MobilePlanModel] { [] }
}

private final class StubReceiptVerificationService: ReceiptVerificationService {
    func verifyReceipt(_ receiptData: ReceiptData) async throws -> ReceiptVerificationResult {
        ReceiptVerificationResult(transactionID: receiptData.appleID, success: true, error: nil)
    }

    func verifyReceipts(_ receipts: [ReceiptData]) async -> [ReceiptVerificationResult] { [] }

    func verifyPendingReceipt() {}
}
