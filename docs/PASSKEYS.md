# Passkeys (WebAuthn)

Passkey sign-in, sign-up and management in the iOS app (issue #1330, MR !1838). Passkeys exist on the Neo screens only (iOS 17+). The legacy iOS 15–16 screens and tvOS have no passkey UI: the TV keeps the login-code flow, which a phone signed in with a passkey, or the website, approves.

The API contract lives in the API repository (`docs/PASSKEYS.md` there). The relying party is `windscribe.com`; the app is tied to it by the `webcredentials:windscribe.com` associated domain, which the entitlements and the site's `apple-app-site-association` already carry.

## Before this can merge

1. **A tagged wsnet release must replace the vendored branch build.** `libs/WSNet.xcframework` is a CI build of the wsnet `feature/passkey-auth` branch (1.5.48 + 6 commits), not a release. It has to be replaced by the first tagged release after 1.5.48 that contains the passkey calls. See `libs/WSNet.md`.
2. **The API must be deployed first.** Until then `Passkeys/*` does not exist: the passkey buttons on Login and Sign Up end in an error. The Account screen hides its Passkeys row and deletion asks for the password or hash as before, because the app recognises an API without passkey endpoints (see "Three answers from `GET /Passkeys`").
3. **A pass on a real device**, see the checklist below. A simulator has no iCloud Keychain account, so the system passkey sheets cannot be completed there.

## What exists

| Area | Files |
| --- | --- |
| System sheets (AuthenticationServices), iOS 16+ | `Windscribe/Managers/SSO/PasskeyManager.swift`; protocol and JSON conversions in `Windscribe/Services/Protocols/PasskeyAuthenticating.swift` |
| API | `APIManager` passkey calls in `Windscribe/API/APIManagerImpl+Account.swift`; models in `Windscribe/Models/API/Passkey.swift`; account surface in `Windscribe/Services/Protocols/PasskeyManaging.swift` |
| Login | "Sign in with a passkey" on `LoginScreen` (both tabs); `LoginScreenViewModel.passkeyButtonTapped()` |
| Sign up | "Sign up with a passkey" (chosen username) on the Standard tab and "Sign up anonymously with a passkey" on the Hashed tab of `SignUpScreen`. Not offered when claiming a ghost account, which needs a password |
| Account → Passkeys | `Windscribe/Features/Account/Passkeys/`: list (name, added, last used), add, remove |
| Account deletion | `AccountViewModel.accountDeletionMethod()` and `confirmCancelAccountWithPasskey()` |

## Rules the code follows

- **Order.** Login and sign-up run token → captcha → options → system sheet → final call, so a captcha is solved before the sheet opens.
- **A 708 never costs a second sheet.** The auth token lives 60 seconds, less than a slow sheet (another device, a QR code, a hesitating user), so the final call can answer 708 although no captcha was shown or it was solved correctly. The server leaves the passkey challenge unspent, so the view model keeps the credential, fetches a new token and sends the same credential and challenge id again: at once when the new token has no captcha, after the captcha otherwise. At most two new tokens per tap; then the server's message is shown. When the new token brings a captcha, no error is shown behind it: the 708 may only mean the token expired, and the user has not attempted this captcha yet.
- **Starting over is rare and never silent for sign-up.** Sign-up never opens the sheet again by itself: every sheet leaves a passkey on the device, so a refusal (1337) is shown and the user decides. Login starts over by itself once per tap, and only when a kept assertion is refused (702) after it outlived the 5-minute challenge; any other 702 is shown.
- **Dismissing a system sheet is not an error.** `PasskeyOutcome.cancelled` ends the flow quietly everywhere. A request with no window to present from fails at once (`PasskeyError.noPresentationAnchor`), and a new request ends an unfinished one as cancelled, so one sheet that never reports back cannot block the next.
- **Account actions end with their screen.** The passkey deletion on the Account screen and the add and remove on the Passkeys screen run in a task the screen cancels when it disappears. A cancelled flow opens no further sheet, makes no further change on the server and shows no error, so an account is never deleted, and the user signed out, after they closed Settings behind a slow sheet. A deletion the server has already carried out still signs the user out. Login and sign-up need none of this: their screen cannot be dismissed while loading.
- **Passwordless is decided by `GET /Passkeys`, never by the username.** An anonymous passkey account has a `0x…` username like a hashed account, but reports `passwordless: 1, hashed_account: 0`; a named passkey account looks like any password account. The Neo Account screen and the Passkeys screen use one rule for "hashed account" (`PasskeyList.isHashedAccount`): the API's `hashed_account`, else a hash-shaped username on an account that has a password.
- **Three answers from `GET /Passkeys`, classified in one place** (`PasskeyAccountState`, used by the Neo Account screen, the legacy iOS screen and tvOS):
  - *A valid list*: `passwordless` and `hashed_account` decide.
  - *Not a passkey API*: an API without the Passkeys controller answers 404 with the body `null`, which surfaces as `Errors.parsingError`. Such an API cannot have passkey or passwordless accounts, so the app behaves exactly as before this feature: the username's shape decides, deletion asks for the password or hash, the Account screen has no Passkeys row, and nothing reports an error. In-app deletion therefore does not depend on the passkey endpoints being deployed, or on them staying deployed.
  - *The request failed* (no network, timeout, failover, a refused session): nothing is known, so nothing is asked for, for any kind of account. An error with a retry on the Neo screen, an error message on the legacy screen and on tvOS: a password or hash prompt could be one the account cannot answer. The exception is an Apple sign-in session, which confirms with Apple either way. Until the call has returned, the Account screen still *shows* a hash-shaped username as a hash; it only never asks for one on that basis.
- **A passwordless account is never asked for a password.** Where the API wants the current password, the app runs `PasskeyManaging.reauthenticate(with:)` (login options → assertion sheet → `Passkeys/reauth`) and sends the single-use `reauth_token` in the password field. One token per request. The only such request in the app today is account deletion.
- **Adding a passkey** needs proof from every account, because a stolen session alone must not be able to add a way to sign in: the current password, the account hash for a hashed account, or, for a passwordless account, a reauth token. A passwordless account therefore sees two system sheets in a row: confirm with an existing passkey, then create the new one. A single sign-on session (Apple, Google) cannot add one: such an account has a random password nobody knows, and the API has no other way to confirm the addition. The screen hides "Add a passkey" and says why.
- **Removing the last passkey of a passwordless account** is refused by the server; its message is shown as is.

## Known gaps

- **Legacy iOS 15–16 screens and tvOS** cannot delete a passwordless account: they have no passkey prompt. Before showing the password prompt they ask `GET /Passkeys` (`APIManager.passkeyAccountState()`), and a passwordless account gets a message that it signs in with a passkey and can be deleted from the app on an iPhone or iPad with iOS 17 or later, or at windscribe.com under My Account. Against an API without passkeys they show the old prompt; when the request fails they show an error and no prompt (see "Three answers from `GET /Passkeys`"). The legacy screens were not run for this change: the only simulator runtime available was iOS 27, which uses the Neo screens.
- **Orphan passkeys.** `Passkeys/register_options` does not say whether a username is free, so a passkey is created on the device before `POST /Users` can answer "taken". The user is left with a passkey for an account that does not exist.
- The Welcome screen has no passkey button: it has no captcha UI, which the login flow can need.
- No AutoFill-assisted sign-in from the username field; the button is the only entry.

## Tests

- `WindscribeTests/Features/PasskeyCodecTests.swift`: base64url, options JSON to request parameters, credential JSON key for key.
- `WindscribeTests/Features/PasskeyAuthenticationTests.swift`: login and sign-up view models, including the 708 retry.
- `WindscribeTests/Features/PasskeyAccountTests.swift`: the Passkeys screen view model and account deletion.
- `WindscribeTests/Managers/PostAuthenticationWireGuardCleanupTests.swift`: the `passkey` and `passkey_signup` authentication modes.

## Real-device checklist

Needs a device signed in to iCloud with iCloud Keychain on, and a build pointed at an environment that has the API.

1. Sign up with a passkey and a chosen username; sign out; sign in with the passkey.
2. Sign up anonymously with a passkey; the account gets a `0x…` username; sign out and back in.
3. Dismiss each system sheet (Cancel, swipe down, backgrounding the app): no error text, loading ends.
4. Force a wrong captcha on the final call: a new captcha appears, and solving it signs in without a second sheet.
5. Sign in from another device with the QR code, and with a passkey created on the website.
6. A passkey synced through iCloud Keychain signs in on a second device.
7. Account → Passkeys: list matches the website; add a passkey with the password, with the hash (hashed account), and without either (passwordless account); a second passkey on the same device is refused by the system (iOS 17.4+).
8. Remove a passkey; removing the last one of a passwordless account shows the server's refusal.
9. Delete a passwordless account: no password prompt, passkey sheet, account deleted, back at Welcome.
10. An Apple sign-in session: no "Add a passkey", explanation shown; deletion still goes through Apple.
11. The first WireGuard connect after a passkey sign-in registers a new key.
