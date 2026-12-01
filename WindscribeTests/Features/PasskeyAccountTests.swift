//
//  PasskeyAccountTests.swift
//  WindscribeTests
//
//  Created by Codescribe on 2026-11-25.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import Testing
@testable import Windscribe

// MARK: - Account → Passkeys

@Suite("Account passkeys")
@MainActor
struct PasskeysScreenTests {

    @Test("The list shows each passkey's name, when it was added and when it was last used")
    func listShowsPasskeys() async {
        let fixture = PasskeysFixture(list: PasskeyList(passkeys: [
            Passkey(id: 7, name: "iPhone", createdAt: 1_795_000_000, lastUsedAt: 1_795_100_000),
            Passkey(id: 8, name: nil, createdAt: 1_795_000_000, lastUsedAt: nil)
        ], passwordless: false))

        #expect(fixture.viewModel.loadState == .loading)
        await fixture.viewModel.load()

        #expect(fixture.viewModel.loadState == .loaded)
        #expect(fixture.viewModel.rows.map(\.id) == [7, 8])
        #expect(fixture.viewModel.rows[0].name == "iPhone")
        #expect(fixture.viewModel.rows[0].added.hasPrefix("\(TextsAsset.Passkey.added): "))
        #expect(fixture.viewModel.rows[0].lastUsed.hasPrefix("\(TextsAsset.Passkey.lastUsed): "))
        #expect(fixture.viewModel.rows[1].name == TextsAsset.Passkey.unnamed)
        #expect(fixture.viewModel.rows[1].lastUsed == TextsAsset.Passkey.neverUsed)
        #expect(fixture.viewModel.canAddPasskey)
    }

    @Test("Against an API without passkeys the screen shows a load error and offers nothing")
    func apiWithoutPasskeysShowsLoadError() async {
        let fixture = PasskeysFixture(list: nil)
        fixture.api.shouldThrowError = true
        fixture.api.customError = Errors.parsingError

        await fixture.viewModel.load()

        #expect(fixture.viewModel.loadState == .failed(Errors.parsingError.description))
        #expect(fixture.viewModel.canAddPasskey == false)
        #expect(fixture.viewModel.rows.isEmpty)
    }

    @Test("A list that cannot be loaded shows the server's message")
    func loadFailureIsShown() async {
        let fixture = PasskeysFixture(list: nil)
        fixture.api.shouldThrowError = true
        fixture.api.customError = PasskeyTestData.apiError(code: 701, message: "Session expired")

        await fixture.viewModel.load()

        #expect(fixture.viewModel.loadState == .failed("Session expired"))
        #expect(fixture.viewModel.canAddPasskey == false)
    }

    @Test("An account with a password is asked for it, and it goes with the add options")
    func addAsksForThePassword() async {
        let fixture = PasskeysFixture(list: PasskeyList(passkeys: [], passwordless: false))
        await fixture.viewModel.load()

        await fixture.viewModel.addPasskeyTapped()

        #expect(fixture.viewModel.addPrompt == .password)
        #expect(fixture.api.passkeyCalls == ["getPasskeys"])

        await fixture.viewModel.addPasskey(currentPassword: "current password")

        #expect(fixture.viewModel.addPrompt == nil)
        #expect(fixture.api.passkeyCalls == ["getPasskeys", "passkeyAddOptions", "addPasskey", "getPasskeys"])
        #expect(fixture.api.lastPasskeyAddPassword == "current password")
        #expect(await fixture.passkeys.registrationRequests.count == 1)
        #expect(fixture.api.lastPasskeyCredentialJson == PasskeyTestData.credentialJson)
        #expect(fixture.api.lastPasskeyChallengeId == "c0ffee")
        #expect(fixture.api.lastAddedPasskeyName == "Test iPhone")
        #expect(fixture.viewModel.alertMessage == nil)
        #expect(fixture.viewModel.isWorking == false)
    }

    @Test("A hashed account is asked for its hash")
    func hashedAccountIsAskedForItsHash() async {
        let fixture = PasskeysFixture(list: PasskeyList(passkeys: [], passwordless: false, hashedAccount: true))
        await fixture.viewModel.load()

        await fixture.viewModel.addPasskeyTapped()

        #expect(fixture.viewModel.addPrompt == .accountHash)
        #expect(fixture.api.passkeyCalls == ["getPasskeys"])
    }

    @Test("When the API leaves the hashed flag out, the username's shape decides, as on the Account screen",
          arguments: [("0x0123456789abcdef0123456789abcdef", PasskeyAddPrompt.accountHash), ("wind_user", .password)])
    func hashedFlagAbsentFallsBackToTheUsernameShape(username: String, prompt: PasskeyAddPrompt) async {
        let fixture = PasskeysFixture(list: PasskeyList(passkeys: [], passwordless: false), username: username)
        await fixture.viewModel.load()

        await fixture.viewModel.addPasskeyTapped()

        #expect(fixture.viewModel.addPrompt == prompt)
    }

    @Test("An account without a password confirms with an existing passkey, then creates the new one")
    func passwordlessAccountConfirmsWithAPasskey() async {
        let fixture = PasskeysFixture(list: PasskeyList(passkeys: [
            Passkey(id: 7, name: "iPhone", createdAt: 1_795_000_000, lastUsedAt: nil)
        ], passwordless: true))
        await fixture.viewModel.load()

        await fixture.viewModel.addPasskeyTapped()

        #expect(fixture.viewModel.addPrompt == nil)
        #expect(fixture.api.passkeyCalls == [
            "getPasskeys", "passkeyLoginOptions", "passkeyReauth", "passkeyAddOptions", "addPasskey", "getPasskeys"
        ])
        // Two sheets, in this order: an assertion with an existing passkey, then the registration.
        #expect(await fixture.passkeys.requestOrder == ["authenticate", "register"])
        #expect(fixture.api.lastPasskeyAddPassword == "reauth-token")
        #expect(fixture.api.lastAddedPasskeyName == "Test iPhone")
        #expect(fixture.viewModel.alertMessage == nil)
        #expect(fixture.viewModel.isWorking == false)
    }

    @Test("Dismissing the confirmation sheet of a passwordless account creates nothing and shows no error")
    func cancelledConfirmationIsSilent() async {
        let fixture = PasskeysFixture(
            list: PasskeyList(passkeys: [], passwordless: true),
            passkeyResult: .success(.cancelled)
        )
        await fixture.viewModel.load()

        await fixture.viewModel.addPasskeyTapped()

        #expect(fixture.api.passkeyCalls == ["getPasskeys", "passkeyLoginOptions"])
        #expect(await fixture.passkeys.requestOrder == ["authenticate"])
        #expect(fixture.viewModel.alertMessage == nil)
        #expect(fixture.viewModel.isWorking == false)
    }

    @Test("A refused confirmation (605) of a passwordless account is shown and nothing is created")
    func refusedConfirmationIsShown() async {
        let fixture = PasskeysFixture(list: PasskeyList(passkeys: [], passwordless: true))
        fixture.api.passkeyError = PasskeyTestData.apiError(code: 605, message: "Passkey could not be verified. Please try again.")
        await fixture.viewModel.load()

        await fixture.viewModel.addPasskeyTapped()

        #expect(fixture.api.passkeyCalls == ["getPasskeys", "passkeyLoginOptions", "passkeyReauth"])
        #expect(await fixture.passkeys.registrationRequests.isEmpty)
        #expect(fixture.viewModel.alertMessage?.message == "Passkey could not be verified. Please try again.")
        #expect(fixture.viewModel.isWorking == false)
    }

    @Test("A wrong password (605) shows the server's message and opens no sheet")
    func wrongPasswordIsShown() async {
        let fixture = PasskeysFixture(list: PasskeyList(passkeys: [], passwordless: false))
        fixture.api.passkeyAddOptionsError = PasskeyTestData.apiError(code: 605, message: "Please enter a valid password.")
        await fixture.viewModel.load()

        await fixture.viewModel.addPasskey(currentPassword: "wrong")

        #expect(fixture.viewModel.alertMessage?.message == "Please enter a valid password.")
        #expect(await fixture.passkeys.registrationRequests.isEmpty)
        #expect(fixture.api.passkeyCalls == ["getPasskeys", "passkeyAddOptions"])
    }

    @Test("Dismissing the passkey sheet adds nothing and shows no error")
    func cancelledAddIsSilent() async {
        let fixture = PasskeysFixture(
            list: PasskeyList(passkeys: [], passwordless: false),
            passkeyResult: .success(.cancelled)
        )
        await fixture.viewModel.load()

        await fixture.viewModel.addPasskey(currentPassword: "current password")

        #expect(fixture.api.passkeyCalls == ["getPasskeys", "passkeyAddOptions"])
        #expect(fixture.viewModel.alertMessage == nil)
        #expect(fixture.viewModel.isWorking == false)
    }

    @Test("A single sign-on session cannot add a passkey and is told why", arguments: ["apple", "google"])
    func ssoSessionCannotAdd(provider: String) async {
        let fixture = PasskeysFixture(list: PasskeyList(passkeys: [], passwordless: false), ssoProvider: provider)
        await fixture.viewModel.load()

        #expect(fixture.viewModel.canAddPasskey == false)
        #expect(fixture.viewModel.showsSSOExplanation)

        await fixture.viewModel.addPasskeyTapped()

        #expect(fixture.viewModel.addPrompt == nil)
        #expect(fixture.api.passkeyCalls == ["getPasskeys"])
    }

    @Test("Removing a passkey waits for confirmation, then deletes it and reloads")
    func removeAfterConfirmation() async {
        let fixture = PasskeysFixture(list: PasskeyList(passkeys: [
            Passkey(id: 7, name: "iPhone", createdAt: 1_795_000_000, lastUsedAt: nil),
            Passkey(id: 8, name: "iPad", createdAt: 1_795_000_000, lastUsedAt: nil)
        ], passwordless: false))
        await fixture.viewModel.load()

        fixture.viewModel.removeTapped(fixture.viewModel.rows[1])

        #expect(fixture.viewModel.rowPendingRemoval?.id == 8)
        #expect(fixture.api.passkeyCalls == ["getPasskeys"])

        await fixture.viewModel.confirmRemoval()

        #expect(fixture.api.lastDeletedPasskeyId == 8)
        #expect(fixture.api.passkeyCalls == ["getPasskeys", "deletePasskey", "getPasskeys"])
        #expect(fixture.viewModel.rowPendingRemoval == nil)
        #expect(fixture.viewModel.alertMessage == nil)
    }

    @Test("The server's refusal to remove the last passkey of a passwordless account is shown")
    func refusedRemovalShowsServerMessage() async {
        let refusal = "This passkey is the only way to sign in to your account. Add another passkey before removing it."
        let fixture = PasskeysFixture(list: PasskeyList(passkeys: [
            Passkey(id: 7, name: "iPhone", createdAt: 1_795_000_000, lastUsedAt: nil)
        ], passwordless: true))
        fixture.api.passkeyError = PasskeyTestData.apiError(code: 1337, message: refusal)
        await fixture.viewModel.load()

        fixture.viewModel.removeTapped(fixture.viewModel.rows[0])
        await fixture.viewModel.confirmRemoval()

        #expect(fixture.viewModel.alertMessage?.message == refusal)
        #expect(fixture.viewModel.rows.map(\.id) == [7])
        #expect(fixture.viewModel.isWorking == false)
    }

    // The screen runs each action in a task it cancels when it goes away.

    @Test("Closing the screen during the confirmation sheet of a passwordless account opens no second sheet")
    func closingDuringConfirmationAddsNothing() async {
        let fixture = PasskeysFixture(
            list: PasskeyList(passkeys: [], passwordless: true),
            screenClosesDuring: "authenticate"
        )
        await fixture.viewModel.load()

        await Task { await fixture.viewModel.addPasskeyTapped() }.value

        #expect(fixture.api.passkeyCalls == ["getPasskeys", "passkeyLoginOptions", "passkeyReauth"])
        #expect(await fixture.passkeys.requestOrder == ["authenticate"])
        #expect(fixture.viewModel.alertMessage == nil)
        #expect(fixture.viewModel.isWorking == false)
    }

    @Test("Closing the screen during the new passkey's sheet adds nothing and shows no error")
    func closingDuringRegistrationAddsNothing() async {
        let fixture = PasskeysFixture(
            list: PasskeyList(passkeys: [], passwordless: false),
            screenClosesDuring: "register"
        )
        await fixture.viewModel.load()

        await Task { await fixture.viewModel.addPasskey(currentPassword: "current password") }.value

        #expect(fixture.api.passkeyCalls == ["getPasskeys", "passkeyAddOptions"])
        #expect(fixture.viewModel.alertMessage == nil)
        #expect(fixture.viewModel.isWorking == false)
    }

    @Test("A screen closed before the sheet opens no sheet")
    func closedBeforeTheSheetOpensNone() async {
        let fixture = PasskeysFixture(list: PasskeyList(passkeys: [], passwordless: false))
        await fixture.viewModel.load()

        let task = Task { await fixture.viewModel.addPasskey(currentPassword: "current password") }
        task.cancel()
        await task.value

        #expect(await fixture.passkeys.registrationRequests.isEmpty)
        #expect(fixture.api.passkeyCalls == ["getPasskeys", "passkeyAddOptions"])
        #expect(fixture.viewModel.isWorking == false)
    }

    @Test("A removal whose screen is already closed removes nothing")
    func closedScreenRemovesNothing() async {
        let fixture = PasskeysFixture(list: PasskeyList(passkeys: [
            Passkey(id: 7, name: "iPhone", createdAt: 1_795_000_000, lastUsedAt: nil)
        ], passwordless: false))
        await fixture.viewModel.load()
        fixture.viewModel.removeTapped(fixture.viewModel.rows[0])

        let task = Task { await fixture.viewModel.confirmRemoval() }
        task.cancel()
        await task.value

        #expect(fixture.api.passkeyCalls == ["getPasskeys"])
        #expect(fixture.viewModel.alertMessage == nil)
        #expect(fixture.viewModel.isWorking == false)
    }
}

// MARK: - Account deletion

@Suite("Account deletion with a passkey")
@MainActor
struct PasskeyAccountDeletionTests {

    @Test("An account without a password confirms its deletion with a passkey: the reauth token goes in the password field")
    func passwordlessDeletionSendsTheReauthToken() async {
        let fixture = AccountDeletionFixture(list: PasskeyList(passkeys: [], passwordless: true))
        fixture.api.cancelAccountSucceeds = true

        #expect(await fixture.viewModel.accountDeletionMethod() == .passkey)

        fixture.viewModel.confirmCancelAccountWithPasskey()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["getPasskeys", "passkeyLoginOptions", "passkeyReauth"])
        #expect(await fixture.passkeys.assertionRequests.count == 1)
        #expect(fixture.api.lastPasskeyCredentialJson == PasskeyTestData.credentialJson)
        #expect(fixture.api.lastPasskeyChallengeId == "decaf")
        #expect(fixture.api.lastCancelAccountPassword == "reauth-token")
        #expect(fixture.sessionManager.logoutUserCalled)
        #expect(fixture.viewModel.alertMessage == nil)
    }

    @Test("An anonymous passkey account is passwordless although its username looks like a hash")
    func passwordlessIsNotDecidedFromTheUsername() async {
        let fixture = AccountDeletionFixture(
            list: PasskeyList(passkeys: [], passwordless: true, hashedAccount: false),
            username: "0x0123456789abcdef0123456789abcdef"
        )

        #expect(await fixture.viewModel.accountDeletionMethod() == .passkey)
    }

    @Test("Dismissing the passkey sheet deletes nothing and shows no error")
    func cancelledSheetIsQuiet() async {
        let fixture = AccountDeletionFixture(
            list: PasskeyList(passkeys: [], passwordless: true),
            passkeyResult: .success(.cancelled)
        )
        _ = await fixture.viewModel.accountDeletionMethod()

        fixture.viewModel.confirmCancelAccountWithPasskey()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["getPasskeys", "passkeyLoginOptions"])
        #expect(fixture.api.lastCancelAccountPassword == nil)
        #expect(fixture.viewModel.alertMessage == nil)
        #expect(fixture.viewModel.loadingState == .success)
        #expect(fixture.sessionManager.logoutUserCalled == false)
    }

    @Test("A failed re-authentication (605) is shown and nothing is deleted")
    func reauthFailureIsShown() async {
        let fixture = AccountDeletionFixture(list: PasskeyList(passkeys: [], passwordless: true))
        fixture.api.passkeyError = PasskeyTestData.apiError(code: 605, message: "Passkey could not be verified. Please try again.")
        _ = await fixture.viewModel.accountDeletionMethod()

        fixture.viewModel.confirmCancelAccountWithPasskey()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.viewModel.alertMessage?.message == "Passkey could not be verified. Please try again.")
        #expect(fixture.api.lastCancelAccountPassword == nil)
        #expect(fixture.sessionManager.logoutUserCalled == false)
    }

    @Test("Closing the Account screen while the passkey sheet is up deletes nothing and signs nobody out")
    func closingDuringTheSheetDeletesNothing() async {
        let fixture = AccountDeletionFixture(
            list: PasskeyList(passkeys: [], passwordless: true),
            screenClosesDuring: "authenticate"
        )
        fixture.api.cancelAccountSucceeds = true
        _ = await fixture.viewModel.accountDeletionMethod()

        fixture.viewModel.confirmCancelAccountWithPasskey()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.passkeyCalls == ["getPasskeys", "passkeyLoginOptions", "passkeyReauth"])
        #expect(fixture.api.lastCancelAccountPassword == nil)
        #expect(fixture.sessionManager.logoutUserCalled == false)
        #expect(fixture.viewModel.alertMessage == nil)
        #expect(fixture.viewModel.loadingState == .success)
    }

    @Test("The Account screen going away cancels the passkey deletion it started")
    func screenDisappearedCancelsTheDeletion() async {
        let fixture = AccountDeletionFixture(list: PasskeyList(passkeys: [], passwordless: true))
        fixture.api.cancelAccountSucceeds = true
        _ = await fixture.viewModel.accountDeletionMethod()

        fixture.viewModel.confirmCancelAccountWithPasskey()
        fixture.viewModel.screenDisappeared()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.api.lastCancelAccountPassword == nil)
        #expect(fixture.sessionManager.logoutUserCalled == false)
        #expect(fixture.viewModel.alertMessage == nil)
        #expect(fixture.viewModel.loadingState == .success)
    }

    @Test("A refused re-authentication after the Account screen closed shows no error")
    func refusalAfterClosingIsQuiet() async {
        let fixture = AccountDeletionFixture(list: PasskeyList(passkeys: [], passwordless: true))
        fixture.api.passkeyError = PasskeyTestData.apiError(code: 605, message: "Passkey could not be verified. Please try again.")
        _ = await fixture.viewModel.accountDeletionMethod()

        fixture.viewModel.confirmCancelAccountWithPasskey()
        fixture.viewModel.screenDisappeared()
        await fixture.viewModel.passkeyTask?.value

        #expect(fixture.viewModel.alertMessage == nil)
        #expect(fixture.viewModel.loadingState == .success)
        #expect(fixture.sessionManager.logoutUserCalled == false)
    }

    @Test("An ordinary account is still asked for its password")
    func ordinaryAccountIsUnchanged() async {
        let fixture = AccountDeletionFixture(list: PasskeyList(passkeys: [], passwordless: false))

        #expect(await fixture.viewModel.accountDeletionMethod() == .dialog(.password))
        #expect(await fixture.passkeys.assertionRequests.isEmpty)
    }

    @Test("A hashed account is still asked for its hash")
    func hashedAccountIsUnchanged() async {
        let fixture = AccountDeletionFixture(
            list: PasskeyList(passkeys: [], passwordless: false, hashedAccount: true),
            username: "0x0123456789abcdef0123456789abcdef"
        )

        #expect(await fixture.viewModel.accountDeletionMethod() == .dialog(.accountHash))
    }

    @Test("An Apple sign-in account still confirms with Apple")
    func appleAccountIsUnchanged() async {
        let fixture = AccountDeletionFixture(list: PasskeyList(passkeys: [], passwordless: false), ssoProvider: "apple")

        #expect(await fixture.viewModel.accountDeletionMethod() == .dialog(.appleSSO))
    }

    @Test("When the passkey state cannot be read, no prompt is chosen, whatever the username looks like",
          arguments: ["wind_user", "0x0123456789abcdef0123456789abcdef"])
    func unknownStateChoosesNoPrompt(username: String) async {
        let fixture = AccountDeletionFixture(list: nil, username: username)

        #expect(await fixture.viewModel.accountDeletionMethod() == .unknown)
        #expect(fixture.viewModel.loadingState == .success)
        #expect(await fixture.passkeys.assertionRequests.isEmpty)

        // Trying again asks the API again, and its answer then decides.
        fixture.api.mockPasskeyList = PasskeyList(passkeys: [], passwordless: true, hashedAccount: false)

        #expect(await fixture.viewModel.accountDeletionMethod() == .passkey)
        #expect(fixture.api.passkeyCalls == ["getPasskeys", "getPasskeys"])
    }

    @Test("An Apple sign-in account confirms with Apple even when the passkey state cannot be read")
    func appleAccountNeedsNoPasskeyState() async {
        let fixture = AccountDeletionFixture(list: nil, ssoProvider: "apple")

        #expect(await fixture.viewModel.accountDeletionMethod() == .dialog(.appleSSO))
    }

    @Test("The Passkeys row opens the passkeys screen")
    func passkeysRowOpensTheScreen() {
        let fixture = AccountDeletionFixture(list: nil)

        #expect(fixture.viewModel.sections.flatMap(\.items).contains { $0.action == .openPasskeys })

        fixture.viewModel.handleRowAction(.openPasskeys)

        #expect(fixture.viewModel.showPasskeys)
    }
}

// MARK: - Hashed account or not

@Suite("Account kind on the Account screen")
@MainActor
struct PasskeyAccountKindTests {
    private static let hashShapedUsername = "0x0123456789abcdef0123456789abcdef"

    @Test("A true hashed account keeps the hash treatment")
    func hashedAccountKeepsHashTreatment() async {
        let fixture = AccountDeletionFixture(
            list: PasskeyList(passkeys: [], passwordless: false, hashedAccount: true),
            username: Self.hashShapedUsername
        )

        await fixture.viewModel.loadSession()

        #expect(fixture.infoTitles == [TextsAsset.Authentication.hash])
        #expect(fixture.viewModel.shouldShowAddEmailButton == false)
        #expect(await fixture.viewModel.accountDeletionMethod() == .dialog(.accountHash))
    }

    @Test("An anonymous passkey account is an ordinary account whose username looks like a hash")
    func anonymousPasskeyAccountIsOrdinary() async {
        let fixture = AccountDeletionFixture(
            list: PasskeyList(passkeys: [], passwordless: true, hashedAccount: false),
            username: Self.hashShapedUsername
        )

        // Before the API has answered, only the username's shape is known.
        #expect(fixture.infoTitles == [TextsAsset.Authentication.hash])

        await fixture.viewModel.loadSession()

        #expect(fixture.infoTitles == [TextsAsset.Authentication.username, TextsAsset.email])
        #expect(fixture.viewModel.shouldShowAddEmailButton)
        #expect(fixture.viewModel.accountEmailStatus == .missing)
        #expect(await fixture.viewModel.accountDeletionMethod() == .passkey)
    }

    @Test("While the passkey state is unknown, the username's shape decides")
    func unknownStateFallsBackToTheUsernameShape() async {
        let fixture = AccountDeletionFixture(list: nil, username: Self.hashShapedUsername)

        await fixture.viewModel.loadSession()

        #expect(fixture.infoTitles == [TextsAsset.Authentication.hash])
        #expect(fixture.viewModel.shouldShowAddEmailButton == false)
        // Shown as a hash for now, but never asked for one on that guess.
        #expect(await fixture.viewModel.accountDeletionMethod() == .unknown)
    }

    @Test("An API that does not say whether the account is hashed leaves the username's shape in charge")
    func missingFlagFallsBackToTheUsernameShape() async {
        let fixture = AccountDeletionFixture(
            list: PasskeyList(passkeys: [], passwordless: false),
            username: Self.hashShapedUsername
        )

        await fixture.viewModel.loadSession()

        #expect(fixture.infoTitles == [TextsAsset.Authentication.hash])
        #expect(await fixture.viewModel.accountDeletionMethod() == .dialog(.accountHash))
    }

    @Test("An ordinary account is unchanged")
    func ordinaryAccountIsUnchanged() async {
        let fixture = AccountDeletionFixture(list: PasskeyList(passkeys: [], passwordless: false, hashedAccount: false))

        await fixture.viewModel.loadSession()

        #expect(fixture.infoTitles == [TextsAsset.Authentication.username, TextsAsset.email])
        #expect(fixture.viewModel.shouldShowAddEmailButton)
        #expect(await fixture.viewModel.accountDeletionMethod() == .dialog(.password))
    }

    @Test("A passwordless account is never a hashed one, even when the API leaves the flag out")
    func passwordlessAccountIsNeverHashed() async {
        let fixture = AccountDeletionFixture(
            list: PasskeyList(passkeys: [], passwordless: true),
            username: Self.hashShapedUsername
        )

        await fixture.viewModel.loadSession()

        #expect(fixture.infoTitles == [TextsAsset.Authentication.username, TextsAsset.email])
    }

    @Test("Against an API without passkeys the Account screen behaves as before: prompt by username, no Passkeys row",
          arguments: [("wind_user", AccountInputDialog.password), ("0x0123456789abcdef0123456789abcdef", .accountHash)])
    func apiWithoutPasskeysBehavesAsBefore(username: String, dialog: AccountInputDialog) async {
        let fixture = AccountDeletionFixture(list: nil, username: username)
        fixture.api.shouldThrowError = true
        fixture.api.customError = Errors.parsingError

        // Before the answer the row is offered; an API without passkeys takes it away.
        #expect(fixture.viewModel.sections.flatMap(\.items).contains { $0.action == .openPasskeys })

        await fixture.viewModel.loadSession()

        #expect(fixture.viewModel.sections.flatMap(\.items).contains { $0.action == .openPasskeys } == false)
        #expect(fixture.infoTitles.first == (dialog == .accountHash ? TextsAsset.Authentication.hash : TextsAsset.Authentication.username))
        #expect(await fixture.viewModel.accountDeletionMethod() == .dialog(dialog))
        #expect(fixture.viewModel.alertMessage == nil)
        // The answer is final: deletion does not ask the API again.
        #expect(fixture.api.passkeyCalls == ["getPasskeys"])
    }
}

// MARK: - What GET /Passkeys tells

@Suite("Passkey account state")
struct PasskeyAccountStateTests {
    @Test("A valid list is the account's state")
    func validListIsKnown() async {
        let api = MockAPIManager()
        let list = PasskeyList(passkeys: [], passwordless: true, hashedAccount: false)
        api.mockPasskeyList = list

        #expect(await api.passkeyAccountState() == .known(list))
    }

    @Test("An answer that is not an API answer (404 with the body null) means an API without passkeys")
    func notAnAPIAnswerIsUnsupported() async {
        let api = MockAPIManager()
        api.shouldThrowError = true
        api.customError = Errors.parsingError

        #expect(await api.passkeyAccountState() == .unsupported)
        // The same body through the real mapping: `null` is not an API error object.
        #expect(APIUtilServiceImpl().mapToAPIError(error: "null") == Errors.parsingError)
        #expect(WSNetErrors.incorrectJson.error == Errors.parsingError)
    }

    @Test("A request that failed or was refused leaves the state unknown", arguments: [
        Errors.noNetwork,
        Errors.unknownError,
        Errors.failOverFailed,
        Errors.sessionIsInvalid,
        Errors.validationFailure,
        PasskeyTestData.apiError(code: 707, message: "Rate limited")
    ])
    func failedRequestIsUnknown(error: Errors) async {
        let api = MockAPIManager()
        api.shouldThrowError = true
        api.customError = error

        #expect(await api.passkeyAccountState() == .unknown)
    }
}

// MARK: - Fixtures

@MainActor
private struct PasskeysFixture {
    let api = MockAPIManager()
    let passkeys: MockPasskeyAuthenticating
    let viewModel: PasskeysScreenViewModel

    init(
        list: PasskeyList?,
        passkeyResult: Result<PasskeyOutcome, PasskeyError> = .success(.credential(PasskeyTestData.credentialJson)),
        ssoProvider: String? = nil,
        username: String = "wind_user",
        screenClosesDuring sheet: String? = nil
    ) {
        api.mockPasskeyList = list
        api.mockPasskeyRegisterOptions = try? PasskeyTestData.registerOptions()
        api.mockPasskeyLoginOptions = try? PasskeyTestData.loginOptions()
        passkeys = MockPasskeyAuthenticating(result: passkeyResult, cancelsCallerDuring: sheet)
        let preferences = StubPreferencesReading()
        preferences.ssoProvider = ssoProvider
        viewModel = PasskeysScreenViewModel(
            passkeyManaging: LegacyPasskeyManager(apiManager: api),
            passkeyAuthenticating: passkeys,
            sessionProvider: PasskeyTestSessionProvider(session: PasskeyTestData.session(username: username)),
            preferencesReading: preferences,
            logger: PasskeyTestLogger(),
            deviceName: "Test iPhone"
        )
    }
}

@MainActor
private struct AccountDeletionFixture {
    let api = MockAPIManager()
    let sessionManager = MockSessionManager()
    let passkeys: MockPasskeyAuthenticating
    let viewModel: AccountViewModel

    /// Titles of the rows in the Account screen's info section.
    var infoTitles: [String] {
        viewModel.sections.first { $0.type == .info }?.items.map(\.title) ?? []
    }

    init(
        list: PasskeyList?,
        passkeyResult: Result<PasskeyOutcome, PasskeyError> = .success(.credential(PasskeyTestData.credentialJson)),
        username: String = "wind_user",
        ssoProvider: String? = nil,
        screenClosesDuring sheet: String? = nil
    ) {
        api.mockPasskeyList = list
        api.mockPasskeyLoginOptions = try? PasskeyTestData.loginOptions()
        passkeys = MockPasskeyAuthenticating(result: passkeyResult, cancelsCallerDuring: sheet)
        let preferences = StubPreferencesReading()
        preferences.ssoProvider = ssoProvider
        viewModel = AccountViewModel(
            hapticFeedback: MockHapticFeedbacking(),
            sessionProvider: PasskeyTestSessionProvider(session: PasskeyTestData.session(username: username)),
            accountManager: LegacyAccountManager(sessionManager: sessionManager, apiManager: api),
            preferencesReading: preferences,
            ssoManaging: PasskeyTestSSOManager(),
            passkeyManaging: LegacyPasskeyManager(apiManager: api),
            passkeyAuthenticating: passkeys,
            logger: PasskeyTestLogger()
        )
    }
}

private struct PasskeyTestSSOManager: SSOManaging {
    func getSession() async throws {}
    func reauthenticate() async throws -> String { "" }
}

private struct PasskeyTestSessionProvider: SessionProviding {
    let session: SessionModel?
    var sessionUpdates: AsyncStream<SessionModel?> { AsyncStream { $0.finish() } }
}
