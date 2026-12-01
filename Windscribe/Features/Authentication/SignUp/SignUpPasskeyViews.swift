//
//  SignUpPasskeyViews.swift
//  Windscribe
//
//  Created by Codescribe on 2026-11-26.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import SwiftUI

/// "Sign up with a passkey" on the Standard tab: the chosen username, no password.
/// Absent when claiming a ghost account, which needs a password.
@available(iOS 17.0, *)
struct SignUpPasskeyButton: View {
    let viewModel: SignUpScreenViewModel
    let claimGhostAccount: Bool
    let isDarkMode: Bool
    /// Runs before the sign-up starts; the screen uses it to dismiss the keyboard.
    let willStart: () -> Void

    var body: some View {
        if !claimGhostAccount {
            PasskeyButton(
                title: TextsAsset.Passkey.signUp,
                isDarkMode: isDarkMode,
                isEnabled: viewModel.isPasskeySignUpEnabled
            ) {
                willStart()
                viewModel.passkeySignUpTapped(ignoreEmailCheck: false)
            }
            .accessibilityIdentifier("signup.passkey")
        }
    }
}

/// "Sign up anonymously with a passkey" on the Hashed tab, with what that means for recovery.
@available(iOS 17.0, *)
struct SignUpAnonymousPasskeySection: View {
    let viewModel: SignUpScreenViewModel
    let isDarkMode: Bool
    /// Runs before the sign-up starts; the screen uses it to dismiss the keyboard.
    let willStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PasskeyButton(title: TextsAsset.Passkey.signUpAnonymously, isDarkMode: isDarkMode) {
                willStart()
                viewModel.anonymousPasskeySignUpTapped()
            }
            .accessibilityIdentifier("signup.anonymousPasskey")

            Text(TextsAsset.Passkey.anonymousExplanation)
                .font(.regular(.footnote))
                .foregroundColor(.from(.iconColor, isDarkMode).opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
