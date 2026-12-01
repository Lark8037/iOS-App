//
//  PasskeysScreen.swift
//  Windscribe
//
//  Created by Codescribe on 2026-11-25.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import SwiftUI

/// Top-level navigation destination for the account's passkeys. Reads
/// `@Environment`, constructs the view model, hands it to the inner view.
@available(iOS 17.0, *)
struct PasskeysScreen: View {
    @Environment(\.passkeyManaging) private var passkeyManaging
    @Environment(\.passkeyAuthenticating) private var passkeyAuthenticating
    @Environment(\.sessionProviding) private var sessionProvider
    @Environment(\.preferencesReading) private var preferencesReading
    @Environment(\.logger) private var logger

    var body: some View {
        let viewModel = PasskeysScreenViewModel(
            passkeyManaging: passkeyManaging,
            passkeyAuthenticating: passkeyAuthenticating,
            sessionProvider: sessionProvider,
            preferencesReading: preferencesReading,
            logger: logger,
            deviceName: UIDevice.current.name
        )

        PasskeysContentView(viewModel: viewModel)
            .navigationTitle(TextsAsset.Passkey.title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

@available(iOS 17.0, *)
private struct PasskeysContentView: View {
    @Environment(\.dynamicTypeXLargeRange) private var dynamicTypeRange
    @Environment(\.lookAndFeel) private var lookAndFeel

    @State private var viewModel: PasskeysScreenViewModel
    @State private var inputText = ""
    /// The running add or removal.
    @State private var actionTask: Task<Void, Never>?

    init(viewModel: PasskeysScreenViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        @Bindable var bindable = viewModel

        ZStack {
            switch viewModel.loadState {
            case .loading:
                MenuLoadingOverlayView(isFullScreen: true)
            case .failed(let message):
                BaseContentView {
                    Text(message)
                        .font(.regular(.callout))
                        .foregroundColor(.from(.infoColor, lookAndFeel.isDarkMode))
                        .multilineTextAlignment(.center)
                        .padding(28)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("passkeys.loadError")
                }
            case .loaded:
                content
            }

            if viewModel.isWorking {
                MenuLoadingOverlayView(isFullScreen: false)
            }
        }
        .dynamicTypeSize(dynamicTypeRange)
        .alert(item: $bindable.alertMessage) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text(alert.buttonText))
            )
        }
        .alert(TextsAsset.Passkey.add, isPresented: Binding<Bool>(
            get: { viewModel.addPrompt != nil },
            set: { if !$0 { viewModel.addPrompt = nil } }
        ), actions: {
            if viewModel.addPrompt == .accountHash {
                TextField(TextsAsset.accountHash, text: $inputText)
            } else {
                SecureField(TextsAsset.Account.accountPasswordTitle, text: $inputText)
            }
            Button(TextsAsset.confirm) {
                let currentPassword = inputText
                inputText = ""
                run { await viewModel.addPasskey(currentPassword: currentPassword) }
            }
            Button(TextsAsset.cancel, role: .cancel) {
                inputText = ""
            }
        }, message: {
            Text(viewModel.addPrompt == .accountHash
                 ? TextsAsset.Passkey.addHashPrompt
                 : TextsAsset.Passkey.addPasswordPrompt)
        })
        .alert(TextsAsset.Passkey.removeTitle, isPresented: Binding<Bool>(
            get: { viewModel.rowPendingRemoval != nil },
            set: { if !$0 { viewModel.rowPendingRemoval = nil } }
        ), actions: {
            Button(TextsAsset.remove, role: .destructive) {
                run { await viewModel.confirmRemoval() }
            }
            Button(TextsAsset.cancel, role: .cancel) { }
        }, message: {
            Text(TextsAsset.Passkey.removeMessage)
        })
        .task {
            await viewModel.load()
        }
        .onDisappear {
            // An add or a removal must not finish after the screen is gone.
            actionTask?.cancel()
        }
    }

    /// Runs an add or a removal as the one task the screen cancels when it goes away.
    private func run(_ action: @escaping @MainActor () async -> Void) {
        actionTask?.cancel()
        actionTask = Task { await action() }
    }

    private var content: some View {
        BaseContentView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(TextsAsset.Passkey.explanation)
                        .font(.regular(.footnote))
                        .foregroundColor(.from(.infoColor, lookAndFeel.isDarkMode))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)

                    if viewModel.rows.isEmpty {
                        Text(TextsAsset.Passkey.none)
                            .font(.regular(.callout))
                            .foregroundColor(.from(.infoColor, lookAndFeel.isDarkMode))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(Color.from(.backgroundColor, lookAndFeel.isDarkMode))
                            .cornerRadius(12)
                            .padding(.horizontal, 16)
                            .accessibilityIdentifier("passkeys.empty")
                    } else {
                        rows
                    }

                    if viewModel.canAddPasskey {
                        addButton
                    }

                    if viewModel.showsSSOExplanation {
                        Text(TextsAsset.Passkey.ssoExplanation)
                            .font(.regular(.footnote))
                            .foregroundColor(.from(.infoColor, lookAndFeel.isDarkMode))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                            .accessibilityIdentifier("passkeys.ssoExplanation")
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(viewModel.rows) { row in
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: "person.badge.key.fill")
                        .foregroundColor(.from(.iconColor, lookAndFeel.isDarkMode))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.name)
                            .font(.medium(.callout))
                            .foregroundColor(.from(.titleColor, lookAndFeel.isDarkMode))
                        Text(row.added)
                            .font(.regular(.footnote))
                            .foregroundColor(.from(.infoColor, lookAndFeel.isDarkMode))
                        Text(row.lastUsed)
                            .font(.regular(.footnote))
                            .foregroundColor(.from(.infoColor, lookAndFeel.isDarkMode))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        viewModel.removeTapped(row)
                    } label: {
                        Image(systemName: "trash")
                            .foregroundColor(.from(.infoColor, lookAndFeel.isDarkMode))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(TextsAsset.remove)
                    .accessibilityIdentifier("passkeys.remove.\(row.id)")
                }
                .padding(.leading, 16)
                .padding(.trailing, 4)
                .padding(.vertical, 12)
                .accessibilityIdentifier("passkeys.row.\(row.id)")

                if row.id != viewModel.rows.last?.id {
                    Rectangle()
                        .frame(height: 1)
                        .foregroundColor(Color.from(.screenBackgroundColor, lookAndFeel.isDarkMode))
                }
            }
        }
        .background(Color.from(.backgroundColor, lookAndFeel.isDarkMode))
        .cornerRadius(12)
        .padding(.horizontal, 16)
    }

    private var addButton: some View {
        Button {
            run { await viewModel.addPasskeyTapped() }
        } label: {
            Text(TextsAsset.Passkey.add)
                .foregroundColor(.from(.titleColor, lookAndFeel.isDarkMode))
                .font(.medium(.callout))
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(14)
                .background(Color.from(.backgroundColor, lookAndFeel.isDarkMode))
                .cornerRadius(12)
                .padding(.horizontal, 16)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("passkeys.add")
    }
}
