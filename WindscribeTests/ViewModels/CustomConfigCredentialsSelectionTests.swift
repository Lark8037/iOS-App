//
//  CustomConfigCredentialsSelectionTests.swift
//  WindscribeTests
//
//  Created by Andre Fonseca on 2026-10-28.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Combine
import Foundation
import Testing
@testable import Windscribe

@MainActor
@Suite("Custom config selection waits for credentials")
struct CustomConfigCredentialsSelectionTests {

    // MARK: - Picker

    @Test("Picking a config that needs credentials asks for them without selecting it")
    func pickerPromptsWithoutSelecting() async {
        let fixture = PickerFixture(requiresCredentials: true)

        let outcome = await fixture.select(Self.config)

        #expect(outcome == .enterCredentials(Self.config.id))
        #expect(fixture.deliveredOnMainThread)
        #expect(fixture.locationsManager.saveLastConnectionTargetCalled == false)
    }

    @Test("Picking a config with its credentials selects it and connects")
    func pickerSelectsAndConnects() async {
        let fixture = PickerFixture(requiresCredentials: false)

        let outcome = await fixture.select(Self.config)

        #expect(outcome == .connect)
        #expect(fixture.locationsManager.lastSavedLocationId == "custom_\(Self.config.id)")
    }

    // MARK: - Enter Credentials

    @Test("Submitting credentials for a new config selects it")
    func submitSelectsConfig() {
        let fixture = EnterCredentialsFixture(isUpdating: false)
        fixture.viewModel.username = "user"
        fixture.viewModel.password = "pass"

        fixture.viewModel.submit()

        #expect(fixture.locationsManager.lastSavedLocationId == "custom_\(Self.config.id)")
        #expect(fixture.locationsManager.lastSaveLastConnectionTargetShouldReconnect == false)
        #expect(fixture.customConfigRepository.saveCustomConfigCallCount == 1)
    }

    @Test("Cancelling keeps the current selection")
    func cancelKeepsSelection() {
        let fixture = EnterCredentialsFixture(isUpdating: false)

        fixture.viewModel.cancel()

        #expect(fixture.locationsManager.saveLastConnectionTargetCalled == false)
        #expect(fixture.viewModel.shouldDismiss)
    }

    @Test("Editing saved credentials doesn't change the selection")
    func editKeepsSelection() {
        let fixture = EnterCredentialsFixture(isUpdating: true)
        fixture.viewModel.username = "user"
        fixture.viewModel.password = "pass"

        fixture.viewModel.submit()

        #expect(fixture.locationsManager.saveLastConnectionTargetCalled == false)
        #expect(fixture.customConfigRepository.saveCustomConfigCallCount == 1)
    }

    // MARK: - Helpers

    static let config = CustomConfigModel(id: "config-1",
                                          name: "Office",
                                          serverAddress: "10.0.0.1",
                                          protocolType: "udp",
                                          port: "1194",
                                          authRequired: true,
                                          saveCredentials: true)
}

// MARK: - Fixtures

private enum PickerOutcome: Equatable {
    case enterCredentials(String)
    case connect
}

@MainActor
private final class PickerFixture {
    let locationsManager = MockLocationsManager()
    let viewModel: CustomConfigPickerViewModel
    private(set) var deliveredOnMainThread = false
    private var cancellable: AnyCancellable?

    init(requiresCredentials: Bool) {
        let customConfigRepository = MockCustomConfigRepository()
        customConfigRepository.requiresCredentialsToReturn = requiresCredentials
        let vpnStateRepository = MockVPNStateRepository()
        vpnStateRepository.configurationState = .initial
        viewModel = CustomConfigPickerViewModel(logger: MockLogger(),
                                                alertManager: MockAlertManager(),
                                                customConfigRepository: customConfigRepository,
                                                vpnStateRepository: vpnStateRepository,
                                                connectivity: MockConnectivityManager(),
                                                locationsManager: locationsManager,
                                                protocolManager: MockProtocolManager())
    }

    func select(_ config: CustomConfigModel) async -> PickerOutcome {
        await withCheckedContinuation { continuation in
            cancellable = viewModel.showEnterCredentialsTrigger.map { PickerOutcome.enterCredentials($0.id) }
                .merge(with: viewModel.configureVPNTrigger.map { PickerOutcome.connect })
                .first()
                .sink { [weak self] in
                    self?.deliveredOnMainThread = Thread.isMainThread
                    continuation.resume(returning: $0)
                }
            viewModel.setSelectedCustomConfig(customConfig: config)
        }
    }
}

@MainActor
private final class EnterCredentialsFixture {
    let locationsManager = MockLocationsManager()
    let customConfigRepository = MockCustomConfigRepository()
    let viewModel: EnterCredentialsViewModelImpl

    init(isUpdating: Bool) {
        viewModel = EnterCredentialsViewModelImpl(logger: MockLogger(),
                                                  lookAndFeelRepository: MockLookAndFeelRepository(),
                                                  vpnManager: MockVPNManager(),
                                                  customConfigRepository: customConfigRepository,
                                                  locationsManager: locationsManager)
        viewModel.setConfig(CustomConfigCredentialsSelectionTests.config, isUpdating: isUpdating)
    }
}
