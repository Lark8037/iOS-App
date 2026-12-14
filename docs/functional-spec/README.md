# Functional spec of the Windscribe app

Everything a user can do in the app and what they get back, section by section. It exists so that
**a test harness can be built per section**, and so that an agent (or a person) can test one flow
without reading the code first.

Traced from `main` (the #1249 head, November 2026). It describes the app **as it behaves today**,
including behaviour that looks wrong; those rows are marked ⚠ and collected in
[known defects](#known-defects-and-oddities). When the code changes, the spec changes in the same MR.

## Sections

| File | Covers | Mostly runs on |
| --- | --- | --- |
| [01-launch-and-session.md](01-launch-and-session.md) | Cold launch, which screen appears, session refresh, account state changes, logout | Simulator |
| [02-welcome-and-auth.md](02-welcome-and-auth.md) | Welcome, Apple sign-in, login, 2FA, captcha, sign up, ghost claim, email, emergency connect | Simulator (emergency connect: device) |
| [03-home.md](03-home.md) | Home screen, location list, favourites, static IPs, custom configs, search, IP view, network card | Simulator, connect states on device |
| [`../VPN_CONNECTION.md`](../VPN_CONNECTION.md) | **The connection**, in its own document: protocols and how they relate, settings × protocol, targets, every way to connect, failures and recovery, network and account situations, the app killed, logging, router recipes and a smoke set | Device |
| [05-preferences.md](05-preferences.md) | Every preference: options, default, storage, and its effect elsewhere | Simulator, effects on device |
| [06-news-and-popups.md](06-news-and-popups.md) | News feed, badge, every popup and its trigger, update prompts, shake for data, refer a friend | Simulator |
| [07-outside-the-app.md](07-outside-the-app.md) | Push, URL scheme, files, quick actions, widget, Shortcuts and Siri | Simulator + device |
| [08-app-lifecycle.md](08-app-lifecycle.md) | Foreground, background, killed while connected, reboot, app update, network changes | Device |
| [09-purchases.md](09-purchases.md) | Upgrade screen, purchase, restore, promo, receipts | Device (sandbox) |
| [10-tvos.md](10-tvos.md) | The tvOS app: what's the same, what's different, remote navigation | tvOS simulator, Apple TV for VPN |

The connection isn't tied to one screen, so it has its own document, in the same row format
(`VPN-nn` IDs). It's both the contract for how the connection behaves and the source for its harness.

## How a behaviour is written

Each behaviour has a stable **ID** (`AUTH-07`) that a test can carry in its name, so a failing test
points straight at the spec row. Rows read as *given → when → then*:

| Column | Meaning |
| --- | --- |
| **ID** | Section prefix + number. Never reused; a removed behaviour keeps its ID, struck through. |
| **Given** | Preconditions: account fixture, connection state, network, settings. |
| **When** | The user action or event. |
| **Then** | What the user sees, and the side effects a test can check. |
| **Run** | Where it can be checked (below). |

### Where a check runs

| Code | Where | Notes |
| --- | --- | --- |
| **U** | Unit test with fakes (`WindscribeTests`) | Fastest. Policy, view models, repositories. |
| **S** | iOS / tvOS simulator, driven by an agent | No Network Extensions in the simulator: no real tunnel. |
| **D** | Physical device | Any real connect or tunnel behaviour, purchases, real push, accelerometer. **Ask the owner first.** |
| **N** | Needs a server-side state | A special account (banned, out of data, 2FA) or a server condition. |

## Fixtures

### Accounts

Accounts come from the macOS Keychain by label (`scripts/test-account.sh`); never from the repo.
Labels that exist today: `free-prod`, `pro-prod`, `free-staging`, `pro-staging`. The spec also uses
these, which still need creating:

| Label | State | Used by |
| --- | --- | --- |
| `free-noemail-prod` | Free, no email (2 GB/month) | Email promo, sign-up warning |
| `free-unconfirmed-prod` | Free, email not confirmed | Confirm email sheet |
| `2fa-prod` | Account with 2FA on (code from an authenticator the tester holds) | AUTH 2FA rows |
| `out-of-data-prod` | Free, data used up (`status = 2`) | Out-of-data popup, static IP still allowed |
| `static-ip-prod` | Pro with at least one static IP | Static IP tab |
| `wg-key-limit-prod` | WireGuard key limit reached | Key limit prompt |
| `alc-prod` | Free with a purchased location (ALC) | Pro location unlocked for a free user |

Banned and expired accounts can't be kept on hand. Test those through **U** with a seeded session,
or through the debug Screen Test menu (below).

### Other state

| Fixture | How to set it |
| --- | --- |
| Logged out, fresh install | Uninstall, or erase the simulator (only one you booted) |
| Offline | Simulator: macOS network off, or Network Link Conditioner "100% loss". Device: airplane mode |
| API unreachable, internet fine | Block the API hosts at the router (see the #1249 router recipe) |
| Location permission | `xcrun simctl privacy <udid> grant location <bundle>` |
| Push | `xcrun simctl push <udid> <bundle> payload.json` |
| URL / quick action | `xcrun simctl openurl <udid> com.windscribe://connect` |
| Shake | Simulator menu Device → Shake (three times within 10 s) |
| Custom config file | Drag a `.ovpn` / `.conf` onto the simulator, or share it to the app |
| Preferences | App group `group.com.windscribe.vpn` defaults; seed before launch in **U**/**S** |

### Debug hooks

- **Screen Test menu.** Preferences has a debug menu that opens every popup directly. It's hard-coded
  off (`isScreenTestEnabled = false` in `Windscribe/Features/Preferences/PreferencesMainViewModel.swift`).
  Turning it on in a test build is the cheapest way to reach popups that need server states.
- **Logs.** Preferences → Help → View/Send debug log. VPN lines are tagged `VPNLifecycle`,
  `WireguardLifecycle` and `VPNFailure` (see `VPN_CONNECTION.md` §16).

## Finding controls: accessibility identifiers

**The iOS app has no accessibility identifiers today.** tvOS has two (`favourite`, `connect`). Until
identifiers are added, a harness finds controls by visible text (strings in
`Windscribe/Constants/UIConstants/UIConstants+Text.swift`), which breaks on localization and copy
changes; run harnesses in English.

Each section ends with the identifiers its harness needs, in the `screen.element` style the Neo
screens use (`home.connectButton`, `login.username`). Adding them is the first piece of harness work,
and it can be done screen by screen as screens are touched. Rows with dynamic content take an id
suffix: `locations.city.<datacenterId>`.

## Keeping it current

This spec and [`../VPN_CONNECTION.md`](../VPN_CONNECTION.md) are only useful while they match the
app. **Every MR that adds or changes user-visible behaviour updates the rows it affects, in the same
MR**:

- a new behaviour gets a new row with the next free ID in its section;
- a changed behaviour changes its row (and the test carrying that ID);
- a removed behaviour keeps its ID, struck through, with the MR that removed it;
- a ⚠ row that gets fixed or confirmed as intended loses its ⚠ and its line in the defects table;
- new screens or controls add their identifiers to the section's list.

The test plan names the spec rows it checks ([TEST_PLAN_TEMPLATE.md](../testing/TEST_PLAN_TEMPLATE.md)),
and the MR checklist asks for the update. If an MR changes behaviour without touching the spec, the
reviewer asks why.

## Building a harness from a section

1. Pick the section file. Its rows are the test cases; its "Identifiers" list is the prerequisite.
2. Group rows by **Run**: U rows become Swift Testing suites; S rows become agent scripts (or XCUITest);
   D rows become a device checklist with log evidence.
3. Name each test after its ID (`AUTH_07_wrongPasswordShowsServerMessage`).
4. Assert **current** behaviour, including ⚠ rows, so any change is noticed. When a ⚠ row is fixed,
   the spec row and its test change together.
5. Report results per ID, in the format of [`../testing/TEST_PLAN_TEMPLATE.md`](../testing/TEST_PLAN_TEMPLATE.md).

The [impact map](../testing/IMPACT_MAP.md) lists what each area sets off elsewhere; use it to pick the
neighbour sections to rerun.

## Known defects and oddities

Found while tracing. Each is also marked ⚠ in its section.

| Where | What | Spec row |
| --- | --- | --- |
| Logout | The server session delete probably never goes out: the auth hash is cleared before the call reads it | SES-14 |
| Ghost claim | The automatic claim prompt opens a normal sign-up (`HomeRouter` drops `claimGhostAccount`) | AUTH-31 |
| Ghost claim | Claiming with an email shows the "without an email" warning; its button claims again | AUTH-34 |
| Ghost claim | Voucher field is shown but not sent | AUTH-35 |
| Ghost account | "Sign Up" for a pro ghost opens Upgrade, not the claim screen | AUTH-32 |
| Sign up | Restrictive network can be presented twice (link + sheet) | AUTH-27 |
| Emergency connect | Config builder removes lines from the array it is iterating | AUTH-46 |
| Emergency connect | Failure shows nothing | AUTH-44 |
| Welcome | "Emergency Connect On" shows for any connected VPN | AUTH-02 |
| Launch | Missing stored session shows Home briefly, then logs out | LCH-04 |
| Home | Pro badge uses `isPremium`; access uses `isUserPro` (unlimited users get no badge) | HOME-05 |
| Home | Deleting the selected custom config never resets the selection | CC-09 |
| Home | Favourites "latency" order puts unknown first; the location list puts it last | FAV-04 |
| Home | Tapping a location while disconnecting shows "Connecting" in the All list | LOC-12 |
| Home | `blur-static-ip-address` blurs every IP | IPV-03 |
| Preferences | Haptics and Auto-Secure New Networks read as off for a moment on a fresh install | PREF-16 |
| Preferences | Connected DNS stored translated; the IKEv2 check compares the English value | PREF-35 |
| Preferences | iOS 17+ Forget Network doesn't close the screen | PREF-47 |
| Preferences | Robert toggle failure has no visible error on iOS 17+ | PREF-61 |
| News | Spinner never stops if 3 retries fail while connecting | NEWS-08 |
| News | No auto-popup on the first launch after install | NEWS-06 |
| Push | Tapping any push, of any type, opens Upgrade | PUSH-06 |
| Quick action | "Network Security" never opens when permission is already granted | URL-07 |
| Quick action | "Notifications" can also push Refer a friend | POP-21 |
| URL | Cold-launch URL has no login check, and a cold-opened config file connects instead of importing | URL-04 |
| URL | URL connect skips the banned / out-of-data checks | URL-02 |
| Shortcuts | Replies are English only; legacy SiriKit lists intents that have no handler | INT-08 |
| Purchase | Some failures leave the spinner on (non-`Errors` from verify, no plan selected, empty plans API) | PAY-09 |
| tvOS | Banned screen's button does nothing | TV-17 |
| tvOS | Expired lazy-login code leaves an empty error and no regenerate button | TV-08 |
| tvOS | Discounted plan and failed plan load hang the upgrade screen | TV-27 |
| tvOS | Privacy accept silently switches connection mode to Manual (iOS sets Auto) | TV-14 |
| Copy | "Apple Sign-In Unsuccesful"; welcome says 69 countries / 134 cities, upgrade says 60 / 130 | AUTH-06 |

Dead code to ignore when reading the source is listed in each section and in the impact map.
