# 10 · tvOS

The Apple TV app: UIKit with storyboards, its own screens in `WindscribeTV/`, and the same shared
managers and repositories as iOS (session, VPN, protocols, locations, latency, purchases). So the
behaviour in [01](01-launch-and-session.md) and the [connection spec](../VPN_CONNECTION.md) mostly applies; this file
covers what's **different** and how to drive it with the remote.

Simulator (`WindscribeTV-Debug`): every screen, login, ghost sign-up, lazy-login code generation,
preferences, logs, news, plan loading. **Apple TV** needed for any connect, purchases and push.

## Driving it with the remote

There's no custom Play/Pause, Menu or long-press handling. Menu/Back goes back one screen or closes a
popup; on Welcome or Home it leaves to the tvOS Home screen. Select presses the focused control.
Arrow moves between some controls are **hand-coded**, so a harness should treat these as fixed
routes:

| Screen | From | Press | Focus goes to |
| --- | --- | --- | --- |
| Home | Connect | Up | Notifications |
| Home | Top row | Left / Right | Settings ↔ Notifications ↔ Help ↔ Upgrade |
| Home | Top row | Down | Connect |
| Home | Connect, or the Locations button | Down | Opens the Server List |
| Server List | First row of tiles (0–3) | Up | Closes the list, back to Home |
| Server List | Tile 0, or a row's Connect | Left | Side menu (widens 90 → 400 pt) |
| Login | Login button | Left | Generate Code |
| Login | Password field | Right | Show/hide icon |

Identifiers: only `favourite` and `connect` on server rows exist. Everything else is found by text or
by tracking focus.

## Launch, welcome, login, sign up

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| TV-01 | Session exists / none | Launch | Home / Welcome. No splash. Same migrations, language, lifecycle start, receipt retry as iOS | S |
| TV-02 | Welcome | — | Slogan, GET STARTED, LOGIN ("If you already have an account." when focused). **No emergency connect, no Sign in with Apple** | S |
| TV-03 | Welcome, no ghost account made on this device | GET STARTED | Creates a **ghost account silently** (token → sign up → user data) → Home | S |
| TV-04 | Ghost already made here, or the token request fails | GET STARTED | Sign Up form | S |
| TV-05 | — | Loading user data fails after GET STARTED | Session cleared, the spinner stops, **nothing shown** | U |
| TV-06 | Login, left panel | GENERATE CODE | Code shown in place of the button ("go to windscribe.com/lazy or iOS Preferences → Account → Lazy Login"). Polled every 5 s. Approved → signs in → Home. No QR code | S, N |
| TV-07 | Code can't be generated | — | "Unable to generate Login code. Check you network connection." | S |
| TV-08 ⚠ | Code expires | — | Polling stops; the error box shows **empty**; the old code stays and Generate doesn't come back | N |
| TV-09 | Login, right panel | Username + password | Like iOS: "@" rejected, captcha (ASCII art, "Type the word above", Verify), 2FA field, errors in an info box; network errors clear when back online | S, N |
| TV-10 | Login | Forgot Password | "Please visit windscribe.com to reset your password" only | S |
| TV-11 | Sign Up | — | Username and password only: no email, voucher or referral | S |
| TV-12 | Ghost | — | **Can't claim** the account: the form always creates a new account | U |

## Home

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| TV-13 | Home | Appears | Connect focused. Top row: Settings, Notifications, Help, and for Free a "X GB LEFT" Upgrade pill (after the session loads). Connect, OFF/ON pill, protocol and port, IP with secure/insecure icon, city and nickname over a faded flag, "Locations" with three flags | S |
| TV-14 ⚠ | First connect, privacy not accepted | Connect | Privacy popup. Accept saves consent and sets **Manual** mode with the suggested protocol (WireGuard and its first port), then connects. iOS sets Auto instead | S, D |
| TV-15 | Home | Connect | Locked for 1 s after a press. Status text contains "OFF" → connect (nothing if offline); otherwise disconnect. Connecting and testing show "ON" with a spinning ring | D |
| TV-16 | Connect result | Out of data / upgrade needed / auth failure / no internet | Out-of-data popup / out-of-data popup / alert / alert | D |
| TV-17 ⚠ | Banned (`3`) | Session update | A banned screen replaces the app; **its button does nothing**: the user is stuck | U |
| TV-18 | Out of data (`2`), Pro expired | Session update | Each popup once per session | U |
| TV-19 | — | Protocol failover, all failed, Manual failed, set-preferred, push primer, Siri, review | **None of these show on TV.** The shared code sends them; no TV screen listens | D |
| TV-20 | Home | viewWillAppear, foreground, every 60 s | Session refresh | U |

## Server list

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| TV-21 | Server List | Open | Side menu: All, Favourites, Static IP. **No search, Custom Config or Streaming** | S |
| TV-22 | All | — | Country tiles; tile 0 "Best Location" when known (selecting it connects). Order follows "Order locations by" | S |
| TV-23 | Country | Select | Server Detail: cities with "NN MS" or "--", Pro icon, favourite ("Add to fav"/"Remove from fav" on focus), Connect | S |
| TV-24 | City | Connect | Out of data (Free) → popup; Pro city (Free) → Upgrade; no servers → "Location Maintenance"; else back Home and connect | S, D |
| TV-25 | Favourites / Static IP empty | Open | "Nothing to see here" / the no-static-IPs text. Static IP rows show latency and IP | S |

## Header buttons

| ID | When | Then | Run |
| --- | --- | --- | --- |
| TV-26 | Help | "Support" popup with the support link, no actions | S |
| TV-28 | Notifications | Titles left, body right, first selected. A link button → "No browser found to open URL. Use iOS app instead."; a promo button → Upgrade with the code. **No unread badge** | S |

## Upgrade

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| TV-29 | Upgrade | Open | Three benefits and a stack of prices. **Selecting a price buys it** (no Continue). **No Restore button** | S |
| TV-30 | Purchase succeeds | — | Verify, session refresh, close; a ghost goes to Sign Up | D |
| TV-31 | — | Cancel the purchase | No alert | D |
| TV-27 ⚠ | Discounted plan selected, or plans fail to load | — | Loading forever | U |

## Preferences

Left list: General, Account, Connection, Privacy, View / Send / Clear Debug Log, Logout.

| ID | Screen | Contents | Run |
| --- | --- | --- | --- |
| TV-32 | General | Language and "Order locations by" only | S |
| TV-33 | Account | Username; email / add email / confirm email (popups: Resend, Change, Close); plan (opens Upgrade for Free), expiry, data left (Free), Cancel Account (password → logout). **No Lazy Login or voucher**: a TV can't approve a lazy login | S |
| TV-34 | Connection | Mode Auto/Manual (Protocol and Port hidden in Auto), all six protocols, Circumvent Censorship, IP Stack Egress | S |
| TV-35 | Privacy | Static Privacy Policy and EULA links | S |
| TV-36 | Logs | View inline; Send ("Sending log...", then alert; offline → failure alert); Clear (yes/no, then alert) | S |
| TV-37 | Logout | Yes/no, then the iOS logout (SES-14), back to Welcome | S |

Missing on TV: Look & Feel, haptics, notification settings, kill switch, Allow LAN, auto-secure and
the network list, custom DNS, per-network preferred protocol, R.O.B.E.R.T., Refer, custom configs,
Siri / widgets / Shortcuts, Help and About panels.

## VPN differences

| ID | Difference | Run |
| --- | --- | --- |
| TV-38 | No kill switch: include-all-networks is iOS only; the reported value is always off | D |
| TV-39 | No IKEv2 fallback | D |
| TV-40 | No Wi-Fi name, so auto-secure and trusted networks don't work in practice; on-demand is still managed with no setting for it | D |
| TV-41 | No widget, Siri, Shortcuts or URL scheme | — |
| TV-42 | Logs and data in Caches, not Documents (the OS can purge them) | S |

## Where to hook

`WindscribeTV/AppDelegate.swift`, `WindscribeTV/Dependencies/{TVAssembler,AppModulesTV,TVWindowSetupService}.swift`,
`WindscribeTV/UI/Authentication/{Welcome,Login,SignUp,ForgotPassword}/`, `WindscribeTV/UI/Main/`,
`WindscribeTV/UI/ServerList/`, `WindscribeTV/UI/Popups/{NewsFeed,Upgrade,PrivacyView}/`,
`WindscribeTV/UI/Preferences/`.
