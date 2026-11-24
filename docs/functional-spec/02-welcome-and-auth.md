# 02 · Welcome, login, sign up, emergency connect

Everything a logged-out user can do. On iOS 17+ these screens are the SwiftUI ones in
`Windscribe/Features/Authentication/`; iOS 16 and older run the legacy `Windscribe/Modules/Authentication/`
screens (same outcomes, different layout; the legacy login also has the login-code flow). tvOS is in
[10](10-tvos.md).

## Welcome

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| AUTH-01 | Logged out | Welcome shows | A 4-page carousel that advances every 4 s and can be swiped. Buttons: **Continue with Apple**, **Log In**, **Can't Connect?**, **Sign Up** | S |
| AUTH-02 ⚠ | Logged out, any VPN connected (not only emergency) | Welcome shows | The "Can't Connect?" label reads "Emergency Connect On" | S, D |
| AUTH-03 | Logged out | Tap Log In / Sign Up | Pushes Login / Sign Up (a new account, not a ghost claim) | S |
| AUTH-04 | Logged out | Tap Can't Connect? | Emergency Connect, full screen (AUTH-40) | S |

There is **no "try for free" ghost sign-up on iOS**. On iOS, a ghost account (no username) comes only
from Apple sign-in. tvOS does create ghost accounts ([10](10-tvos.md)).

## Continue with Apple

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| AUTH-05 | Logged out, Apple ID available | Continue with Apple → approve | All buttons disabled while loading. Session created, WireGuard keys cleared, `ssoProvider = apple` saved, user data prepared, emergency configs cleaned → Home | D |
| AUTH-06 ⚠ | Logged out | Cancel the Apple sheet | Alert "Apple Sign-In Unsuccesful" (sic) / "Apple login canceled" | D |
| AUTH-07 | Logged out | Apple returns no identity token | Same alert, "Unable to obtain Apple identity token." | U |
| AUTH-08 | Logged out | The API returns an error | Same alert with the server's message | U |
| AUTH-09 | Logged out, API unreachable (`failOverFailed`) | Continue with Apple | The alert **and** the Restrictive Network screen | U |

## Login

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| AUTH-10 | Login, Standard tab | Type username and password | Login enabled only when both are longer than 2 characters | S |
| AUTH-11 | Login | Username contains "@" | No API call. "Please login with your username, not your email"; the field turns to warning style | S |
| AUTH-12 | Login, valid account (`free-prod` / `pro-prod`) | Tap Login | Dim overlay, back button hidden. Then session saved, login date and current Wi-Fi saved, WireGuard keys cleared, server list and a second session fetch, user data prepared (best location, ping of 10 nearby servers, credentials, server config, port map, news, static IPs), emergency configs cleaned → Home cross-fades in with the best location selected | S |
| AUTH-13 | Login | Wrong password, too many attempts, banned, unknown user | The server's `errorMessage`, shown as-is in red under the fields. No client mapping | S, N |
| AUTH-14 | Login, `2fa-prod`, 2FA field closed | Tap Login | Code 1340 → "2FA code is required"; the 2FA field opens | N |
| AUTH-15 | Login, 2FA field open | Wrong code | Code 1341 → "Invalid 2FA code, please try again." | N |
| AUTH-16 | Login | The server asks for a captcha | Slide-puzzle overlay. Cancel closes it; submit sends offset and trail and continues | N |
| AUTH-17 | Login | Captcha images can't be decoded | "Captcha image decoding failed. Please try again later." | U |
| AUTH-18 | Login | Auth token request fails | "Authentication Token retrieval failed. &lt;error&gt;" | U |
| AUTH-19 | Login, offline | Tap Login | The network error text. It clears by itself when the network returns | S |
| AUTH-20 | Login, API unreachable | Tap Login | On a cold run, possibly the "SSL Error… Ignore SSL errors?" prompt (once per launch, only with no tunnel up). Then the Restrictive Network screen | N |
| AUTH-21 | Login succeeded | Preparing user data fails | The session is cleared; the user stays on Login with the error | U |
| AUTH-22 | Login, Hashed tab | Paste or import (upload icon) a hash | Login enabled when not empty; the hash is used as username and password. API error turns the hash field red | S |
| AUTH-23 | Login | Switch tabs, or focus a field | The error clears | S |
| AUTH-24 | Login | Tap "Forgot password?" | Safari at the forgot-password page | S |

## Sign up (new account)

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| AUTH-25 | Sign Up, Standard tab | Fill fields | Sign Up enabled when username ≥ 3, password ≥ 3 and confirm matches. Generate icons fill username (1 s cooldown) and password + confirm | S |
| AUTH-26 | Sign Up | Tap Sign Up with bad input | Checked in order: username not letters/numbers/underscore → "Must only contain letters, numbers and underscores."; password &lt; 8 → "Must be longer than 7 characters."; mismatch → "Passwords do not match"; bad email → "Enter a valid email." | S |
| AUTH-27 ⚠ | Sign Up, API unreachable | Tap Sign Up | Restrictive Network screen; it can be presented twice (a link and a sheet share one flag) | U |
| AUTH-28 | Sign Up, email empty | Tap Sign Up | Full-screen warning "Without an email, your free account will be limited to 2GB/Mo…": Continue without email / Back | S |
| AUTH-29 | Sign Up | Toggle "Got Voucher Code?" / "Referred by someone?" | Fields appear. The referrer field stays disabled with "Please provide an email first" until the email is valid | S |
| AUTH-30 | Sign Up | Username taken (503/600), email exists (1338), confirmed email can't change (1339), other | "Awww! This username is taken." / "Awww! This email already exists." / "Cannot change existing email because it is already confirmed." / server message | N |
| AUTH-36 | Sign Up, Hashed tab | Open it | Generated hash with Regenerate / Upload / Download / Copy ("Copied"); voucher; a required "I have backed up…" checkbox gates Sign Up. No email or referral | S |
| AUTH-37 | Sign Up | Valid new account | Same sequence as AUTH-12 → Home. **Creates a real account**: use staging, or accept the cleanup cost | S, N |

## Ghost account and account setup

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| AUTH-31 ⚠ | Pro ghost | Home loads | Routes to account setup once per Home. ⚠ The Home router drops the claim flag, so a normal (legacy) sign-up opens instead of "Account setup" | S, U |
| AUTH-32 ⚠ | Pro ghost | Preferences → Account → Ghost Account → Sign Up | Opens **Upgrade**, not the claim screen | U |
| AUTH-33 | Free ghost | Preferences → "Setup account and login", or Ghost Account → Sign Up | "Account setup": no tabs, no referral, plus "Setup later" (goes back) | S |
| AUTH-34 ⚠ | Free ghost on Account setup | Claim with an email | The "Without an email…" warning appears (inverted condition); its button claims again. The legacy screen goes to Confirm Email instead | U |
| AUTH-35 ⚠ | Account setup | Enter a voucher | The field is shown, but the voucher is never sent | U |
| AUTH-38 | Account setup, valid input | Claim | Free → session refresh → Home. Pro → user data prepared (errors ignored) → Home | N |
| AUTH-39 | Ghost account bought Pro | Purchase finishes | Account setup opens ([09](09-purchases.md) PAY-07) | D |

## Email

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| AUTH-50 | Free, no email, no purchased locations | Preferences | "Add Email (Get 10GB/Mo)" when the promo is on, else "Add Email" | S |
| AUTH-51 | Enter Email | Type | Continue enabled when longer than 3 characters with "@" and "." Success → session refresh; failure → inline error | S |
| AUTH-52 | Email not confirmed (`free-unconfirmed-prod`) | Open Confirm Email | Resend (disables after tap, success alert), Change Email, Close (refreshes the session). Closes itself once confirmed | S |

## Emergency connect

For users who can't reach the API at all (censored networks). It connects to a Windscribe server
using OpenVPN endpoints that the networking library knows without the API, so the user can log in.

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| AUTH-40 | Logged out, online or not | Open Emergency Connect | "Can't access Windscribe? Connect to our servers to unblock your restrictive network." Connect, Cancel, and X (iPhone) | S |
| AUTH-41 | Emergency Connect | Tap Connect | "CONNECTING" spinner. Builds OpenVPN configs from the library's endpoints, saves one as the custom config "emergency config", selects it, connects with no account checks, no kill switch, LAN allowed, no connectivity test. On error, tries the second endpoint once | D |
| AUTH-42 | Emergency connected | Screen | "You are now connected to Windscribe server. Try to login again."; the button reads Disconnect | D |
| AUTH-43 | Emergency connected | Tap Disconnect | Button reads Disconnecting (taps ignored). Emergency config removed, location back to best location, disconnect | D |
| AUTH-44 ⚠ | Emergency Connect | The connect fails, or there are no endpoints | Back to the start state. **No visible error**; only a log line | D |
| AUTH-45 | Emergency connected | Log in, sign up or Apple sign-in | Emergency configs removed, VPN disconnected, protocols refreshed; then the normal Home | D |
| AUTH-46 ⚠ | — | Config built from endpoints | Lines are removed from the array while it's iterated, so later edits can hit shifted lines | U |
| AUTH-47 | Staging build | Tap Connect | Alert "No Emergency Connect in Staging" | S |

## Restrictive network

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| AUTH-48 | API unreachable on login, sign-up or Apple sign-in | Screen shows | Export logs (share sheet), Contact support (Safari), Cancel | S |

## Identifiers this harness needs

`welcome.apple`, `welcome.login`, `welcome.emergency`, `welcome.signup`, `welcome.carouselPage`;
`login.mode` (Standard/Hashed), `login.username`, `login.password`, `login.forgotPassword`,
`login.twoFactorToggle`, `login.twoFactorCode`, `login.hash`, `login.hashUpload`, `login.error`,
`login.submit`, `captcha.slider`, `captcha.cancel`; `signup.username`, `signup.generateUsername`,
`signup.password`, `signup.generatePassword`, `signup.confirmPassword`, `signup.email`,
`signup.voucherToggle`, `signup.voucher`, `signup.referralToggle`, `signup.referral`,
`signup.hashRegenerate`, `signup.hashUpload`, `signup.hashDownload`, `signup.hashCopy`,
`signup.hashBackedUp`, `signup.submit`, `signup.setupLater`, `signup.login`, `signup.noEmailContinue`,
`signup.noEmailBack`; `emergency.connect`, `emergency.cancel`, `emergency.close`, `emergency.status`;
`restrictiveNetwork.exportLogs`, `restrictiveNetwork.support`, `restrictiveNetwork.cancel`;
`enterEmail.field`, `enterEmail.continue`; `confirmEmail.resend`, `confirmEmail.change`,
`confirmEmail.close`.

## Where to hook

`Windscribe/Features/Authentication/{Welcome,Login,SignUp,EmergencyConnect}/`,
`Windscribe/Services/Protocols/{LoginAuthenticating,SignUpAuthenticating,EmergencyConnecting}.swift`,
`Windscribe/Managers/SSO/SSOManager.swift`, `Windscribe/Managers/HashAuth/HashAuthManager.swift`,
`Windscribe/Repository/EmergencyConnect/EmergencyRepositoryImpl.swift`,
`Windscribe/Models/API/APIError.swift` (error-code table), `Windscribe/Features/Popups/RestrictiveNetwork/`,
`Windscribe/Features/Account/{ConfirmEmail,EnterEmail}/`.

Dead or unreachable: `Errors.disposableEmail` (no code produces it), `SetupLaterPrompt` (empty enum),
`AccountStatusType.canTakeAction` (always true).
