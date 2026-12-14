//
//  AccountPlanRowsTests.swift
//  WindscribeTests
//
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import Testing
@testable import Windscribe

@Suite("Account page Plan section")
struct AccountPlanRowsTests {
    @Test("Unlimited (plan -9) shows its name instead of the Pro badge")
    func unlimitedPlan() {
        let session = makeSession(billingPlanId: -9)
        let rows = AccountRowModel.planRows(from: session)

        #expect(rows.map(\.type) == [
            .textRow(title: TextsAsset.Account.plan, value: TextsAsset.unlimited),
            .textRow(title: TextsAsset.Account.resetDate, value: session.getNextReset())
        ])
    }

    @Test("Pro shows the Pro badge and the expiry date", arguments: [1, -9])
    func proPlan(billingPlanId: Int) {
        let session = makeSession(premium: true, billingPlanId: billingPlanId)
        let rows = AccountRowModel.planRows(from: session)

        #expect(rows.map(\.type) == [
            .textImageRow(title: TextsAsset.Account.plan, imageName: ImagesAsset.proUserIcon),
            .textRow(title: TextsAsset.Account.expiryDate, value: "2026-12-01")
        ])
    }

    @Test("Free and Build-a-Plan show their name, reset date and data left", arguments: [false, true])
    func meteredPlan(custom: Bool) {
        let session = makeSession(alc: custom ? ["US"] : [])
        let rows = AccountRowModel.planRows(from: session)

        #expect(rows.map(\.type) == [
            .textRow(title: TextsAsset.Account.plan,
                     value: custom ? TextsAsset.General.custom : TextsAsset.Account.freeAccountDescription),
            .textRow(title: TextsAsset.Account.resetDate, value: session.getNextReset()),
            .textRow(title: TextsAsset.Account.dataLeft, value: "\(session.getDataLeft())/\(session.getDataMax())")
        ])
    }

    private func makeSession(premium: Bool = false, billingPlanId: Int = 0, alc: [String] = []) -> SessionModel {
        SessionModel(
            sessionAuthHash: "fixture", username: "windscribe", userId: "fixture", email: "user@example.com",
            emailStatus: true, trafficUsed: 2_684_354_560, trafficMax: 10_737_418_240, status: 1,
            billingPlanId: billingPlanId, isPremium: premium, premiumExpiryDate: "2026-12-01", regDate: 0,
            lastReset: "2026-10-15", locRev: 0, locHash: "", amneziawgConfigId: "", alc: alc, sipCount: []
        )
    }
}
