# 01 · Launch, session and logout

What decides the first screen, how the account session stays fresh, what the app does when the
account changes underneath it, and what logout clears. The welcome and login screens themselves are
in [02](02-welcome-and-auth.md); foreground and background behaviour is in [08](08-app-lifecycle.md).

## The session in one paragraph

The app holds a **session**: the account as the server last described it (username, Free/Pro,
data used and allowed, status, email and its confirmation, static IP count, purchased locations).
The auth hash lives in the keychain; a copy of the session is cached in the keychain too, so the app
can start offline. Almost every account-related reaction in the app starts from a session update
(see the [impact map](../testing/IMPACT_MAP.md#session-update-the-hub)).

Account **status** values: `1` active, `2` out of data, `3` banned. **Pro** means `isPremium` for the
badge and `isUserPro` (premium, or the unlimited plan `-9`) for access.

## Launch

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| LCH-01 | Fresh install (never launched) | Launch | Welcome screen, no splash. Any auth hash left in the keychain by a previous install is wiped. `first-install` is recorded once | S |
| LCH-02 | Logged in (auth hash in keychain) | Launch | Black logo splash, Home behind it; the splash fades after ~1.5 s. Home shows the cached session: no network needed | S |
| LCH-03 | Logged in, API unreachable or offline | Launch | Home from the cached session. No error. The failed refresh only triggers the VPN disconnect-reason check, never logout | S |
| LCH-04 ⚠ | Auth hash present, cached session missing | Launch | Home appears behind the splash, then the app **logs out** and cross-fades to Welcome | U |
| LCH-05 | Logged in; the tunnel recorded `invalidSession`, or the last connect error was "session invalid" | Launch | Logout → Welcome | U |
| LCH-06 | Logged in; the tunnel recorded another disconnect reason (account limitation, auth failure, Free↔Pro change) | Launch | VPN profiles reset (VPN off), forced session refresh. User stays on Home | U, D |
| LCH-07 | The tunnel was stopped by an app update | Launch | All VPN profiles reset: the user opens a disconnected app with auto-connect off | D |
| LCH-08 | VPN disconnected | Launch | The server-list country override (advanced parameter) is cleared | U |
| LCH-09 | A purchase receipt failed verification earlier | Launch | Verification is retried (3 tries); see [09](09-purchases.md) | U |
| LCH-10 | Logged in, online | Launch | In order: session refresh, anti-censorship refresh, update check (at most daily), news, locations and server list | U |
| LCH-11 | First Home of the launch, privacy not accepted | Home loads | Privacy popup ([06](06-news-and-popups.md) POP-05) | S |
| LCH-12 | First login on this install | Home loads | Best location is selected | S |

The screen choice depends **only** on whether an auth hash exists, never on session validity,
ghost status or account status.

## Session refresh

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| SES-01 | Home exists | Every 60 s | Session refresh. The timer starts with Home and stops on logout | U |
| SES-02 | Logged in | Launch, every foreground, routing-type change, login/sign-up/claim, purchase or restore, push `user_downgraded`/`user_expired`, push token registered, VPN auth failure, opening Account / Confirm email / Enter email | Session refresh | U |
| SES-03 | A refresh is running | A non-forced refresh is requested | It returns at once with the current (possibly stale) session. Restore waits instead | U |
| SES-04 | Logged in | Refresh fails with `sessionIsInvalid` (701) or `validationFailure` (501/502) | **Logout** → Welcome, no warning | U |
| SES-05 | Logged in | Refresh fails any other way (offline, 5xx) | Logged only. The cached session stays | U |
| SES-06 | Free user using data | Each 60 s tick | Counts as a session change (data used changed): re-ping and best-location check run. Best location can jump | U |

## When the account changes

What a session update sets off, by change. All are **U** with a seeded session, and **N** for real
accounts.

| ID | Change | Then |
| --- | --- | --- |
| SES-07 | Status becomes anything other than active | WireGuard keys deleted (next WireGuard connect re-registers) |
| SES-08 | Banned (`3`) | VPN disabled. Home shows the Banned popup once per Home lifetime. Connect and location taps show it again and don't connect, static IP included |
| SES-09 | Out of data (`2`) | VPN disabled unless a custom config is selected. Out-of-data popup once per Home lifetime ("reset on &lt;date&gt;", Upgrade / Back). Connect shows it again, except for static IPs |
| SES-10 | Pro → Free | 3 s wait, then server list refetched, OpenVPN/IKEv2 credentials renewed, WireGuard keys deleted. Pro-expired popup once (not if Banned or Out of data was shown in the same update). Connected to a Pro location → disconnect |
| SES-11 | Free → Pro | Server list refetched, credentials renewed, keys deleted. Pro badge, footer gone, Pro locations unlocked |
| SES-12 | Ban or out-of-data lifted | Credentials renewed |
| SES-13 | Static IP count or purchased locations change | Static IPs (and their pings) or server list refetched |
| SES-15 | Any change | `userStatus` written to shared storage **last**, after the network calls; the tunnels read it (see coupling 2 in the impact map) |
| SES-16 | Pro ghost account (no username) | Home routes to the account setup screen once ([02](02-welcome-and-auth.md) AUTH-31) |
| SES-17 | Email confirmed elsewhere | The Confirm Email sheet closes itself; email prompts disappear |

## Logout

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| SES-14 ⚠ | Logged in (not ghost) | Preferences → Log Out → confirm | Cross-fade to Welcome (0.3 s), any modal dismissed. Cleared: VPN profiles, SSO sign-in, session and auth hash, cached session, WireGuard keys, connection count, app badge, custom configs, the whole local database, favourites, selected and best location, update-check timestamps. The user scope is rebuilt. ⚠ The server-side session delete runs after the auth hash is cleared, so it likely fails and the server session survives | S, U |
| SES-18 | Logged in | Preferences → Log Out → Cancel | Nothing changes | S |
| SES-19 | Ghost account | Preferences | There is no Log Out row | S |
| SES-20 | Logged in | Cancel account (password, hash or Apple re-auth) succeeds | Same as SES-14 | N |
| SES-21 | Connected | A connect error is classified "session logout" | Same as SES-14 | U |
| SES-22 | — | After logout | **Kept**: the widget's last location (widget still shows it), `first-install`, a pending receipt, language, appearance | S |
| SES-23 | Logged out and in again in the same launch | Push arrives | ⚠ May be ignored: some objects keep the pre-logout repository (impact map coupling 5, not reproduced) | D |

There's no dedicated message for "logged out on another device", "account deleted" or "banned on the
server": they arrive as SES-04 or SES-08.

## Identifiers this harness needs

`welcome.root`, `home.root` (to tell which root the launch landed on), `splash.root`,
`preferences.logout`, `alert.logout.confirm`, `alert.logout.cancel`, `popup.accountStatus.primary`,
`popup.accountStatus.secondary`.

## Where to hook

`Windscribe/AppDelegate.swift`, `Windscribe/Managers/Window/WindowSetupService.swift`,
`Windscribe/Managers/Lifecycle/LifecycleManager.swift` (`onAppStart`, `disconnectToUpdateSession`),
`Windscribe/Managers/Session/SessionManager.swift` (`keepSessionUpdated`, `checkForStatus`,
`checkForSessionChange`, `logoutUser`), `Windscribe/Repository/User/UserSessionRepository.swift`,
`Windscribe/ViewControllers/MainViewController/MainViewController+Selector.swift`
(`updateUIForSession`), `Windscribe/Modules/Popup/AccountStatus/`. Existing tests:
`WindscribeTests/Features/PreferencesLogoutStateTests.swift`,
`WindscribeTests/Managers/LifecycleManagerTests.swift`.
