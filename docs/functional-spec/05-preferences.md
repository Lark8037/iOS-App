# 05 · Preferences

Every preference: its options, default, where it's stored, and **what it changes elsewhere**, which
is what most tests need. iOS 17+ runs the SwiftUI screens in `Windscribe/Features/**`; iOS 16 and
older run `Windscribe/Modules/Preferences/**`. Behaviour is the same unless a row says otherwise.

Settings live in the app group `UserDefaults` (`group.com.windscribe.vpn`), which the tunnel
extensions and the widget read too. Keys are in `Windscribe/Data/Preferences/SharedKeys.swift`,
defaults in `Windscribe/Constants/DefaultValues.swift`. Screens store the internal value ("Auto",
"Geography"), not the translated label, except where noted.

**Effect** column shorthand: **now** = immediate; **next connect** = applied when the VPN profile is
next built (or when iOS restarts the tunnel on demand); **reconnects** = reconnects at once if
connected.

## Main

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| PREF-01 | Logged in, not ghost | Open Preferences | Rows: General, Account, Connection, R.O.B.E.R.T., Refer for Data (free non-ghost only), Look & Feel, Help Me, About, Log Out | S |
| PREF-02 | Ghost | Open | Same without Log Out and Refer for Data | S |
| PREF-03 | Not ghost, no email | — | "Add Email", or "Add Email (Get 10GB/Mo)" when the promo applies → Enter Email | S |
| PREF-04 | Ghost, no email | — | "Setup Account" + "Login" | S |
| PREF-05 | Email unconfirmed | — | "Confirm Email" → Confirm Email sheet | S |
| PREF-06 | Account row | Tap | Pro ghost without email → account setup; other ghost → Ghost Account screen; others → Account | S |
| PREF-07 | Haptics on | Tap any row | Medium haptic | D |

Log Out: [01](01-launch-and-session.md) SES-14.

## General

| ID | Setting | Options (default) | Key | Effect | Run |
| --- | --- | --- | --- | --- | --- |
| PREF-10 | Location Order | Geography / Alphabet / Latency (Geography) | `OrderLocationsBy` | **now**: lists re-sort, countries collapse ([03](03-home.md) LOC-05) | S |
| PREF-11 | Language | 19 languages (device language if supported, else English) | `LanguageManagerSelectedLanguage` | **now**, no restart: all text, the selected location name and lists refresh | S |
| PREF-12 | Location Load | toggle (off) | `serverHealth` | **now**: load circles in All and Favourites | S |
| PREF-13 | Haptic Feedback | toggle (on) | `hapticFeedback` | **now**: app-wide haptics | D |
| PREF-14 | Enable Notifications | "Open Settings" | — | Not yet asked → iOS permission prompt; asked → the app's iOS Settings page | S |
| PREF-15 | Version | info | — | "vX.Y (build)" | S |
| PREF-16 ⚠ | Fresh install | Open General / Network Options | Haptics and Auto-Secure New Networks can show **off** for a moment (the first read returns `false`; the real default is on) | S |

## Account

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| PREF-20 | Logged in | Open Account | Full-screen loader while the session refreshes; on failure the cached session; with none, an error | S |
| PREF-21 | Any | — | "Username" (tap to copy, "Copied"), or "Hash" for hash accounts | S |
| PREF-22 | No email (not hash) | — | Email "None" and "Add Email" | S |
| PREF-23 | `free-unconfirmed-prod` | Tap Resend | Loader, then "email sent" or an error alert | N |
| PREF-24 | Pro / Free | — | Plan (Pro icon or Free text), expiry date (Pro) or reset date (Free), "Data Left x/y" (Free) | S |
| PREF-25 | Not Pro | Tap Upgrade to Pro | Upgrade sheet | S |
| PREF-26 | Logged in | Cancel Account | Hash account → hash field; Apple → Apple re-auth; others → password. Success → logout; failure → error alert. **Destroys the account**: never on a shared test account | N |
| PREF-27 | Apple or Google sign-in, confirmed email | Reset Password | Sent; the button hides | N |
| PREF-28 | Logged in | Lazy Login → enter the code a TV or browser shows | Approves that login; "Lazy Login" alert or error alert | N |
| PREF-29 | Any | — | There's no edit-email control here; only Confirm Email → Change Email | S |

Ghost Account screen: info text, Sign Up, Login ([02](02-welcome-and-auth.md) AUTH-32/33).

## Connection

| ID | Setting | Options (default) | Key | Effect | Run |
| --- | --- | --- | --- | --- | --- |
| PREF-30 | Connection Mode | Auto / Manual (Auto) | `connection-mode` | Protocol list rebuilt, **no reconnect** (VPN-08). Manual shows Protocol and Port | U, D |
| PREF-31 | Protocol (Manual) | WireGuard, IKEv2, UDP, TCP, Stealth, WStunnel (WireGuard) | `selectedProtocol` | Saves the protocol's first port too (none if the port map is empty). Home's protocol and port update. **No reconnect** | S, D |
| PREF-32 | Port (Manual) | from the port map (443) | — | Same as above | S |
| PREF-33 | IP Stack: Egress (WireGuard only) | Auto / IPv4 Only (Auto) | `ipStackEgress` | **next connect**: WireGuard uses IPv6 only when Auto and the server supports it | D |
| PREF-34 | Connected DNS | Auto / Custom (Auto); Custom adds a field | `connected-DNS`, `connectedDNSValue` | **next connect** (WireGuard and OpenVPN only). Accepts IPv4/IPv6, `https://` DoH, or a DoT hostname (resolved before saving). **Invalid input is ignored silently.** X clears it | S, D |
| PREF-35 ⚠ | Connected DNS row visibility | — | — | Hidden for Manual + IKEv2. Stored as translated text, so in another language the row can also disappear for IKEv2 in Auto | S |
| PREF-36 | Always on VPN (kill switch) | toggle (off) | `killSwitch` | **next connect**. iOS 15.1+: on a private local address, include-all-networks = this value and exclude-local = Allow LAN; on a public address both are forced (all networks in, LAN out). iOS 16+: Allow LAN off forces include-all-networks on. **With both defaults off, all traffic is already tunnelled**; the toggle only changes something when Allow LAN is on | D |
| PREF-37 | Allow LAN Traffic | toggle (off) | `allowLanMode` | **next connect**, as above. IKEv2 on iOS 16+ with kill switch on or LAN off uses the server hostname, not its IP | D |
| PREF-38 | Hydra profile (iOS 17+) | Import JSON / Remove | — | **reconnects** only when connected to a normal location whose hydra routing changed. Bad file → "Couldn't import the hydra profile". Unreadable saved profile is listed as "not in use" | S, D |
| PREF-39 | Info rows | Tap | Safari explainer page | S |

The `firewall` setting exists in storage with no iOS screen (tvOS reads it). The Ingress IP stack row
is never shown.

## Network Options and Network Settings

A network is either **secured** (the VPN auto-connects there) or **trusted** (auto-secure off: iOS
drops the VPN there). Cellular is one entry, "Cellular".

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| PREF-40 | — | Open Network Options | "Auto-Secure New Networks" toggle (on, `AutoSecureNewNetworks`); CURRENT NETWORK; ALL NETWORKS with Secured/Unsecured | S |
| PREF-41 | Auto-Secure New Networks off | Join a never-seen Wi-Fi | Saved as trusted; rules rebuilt. Existing networks unchanged | D |
| PREF-42 | Network Settings | Turn Auto-Secure off | Network trusted, its preferred protocol turned off, **auto-connect rules rebuilt now**. Current network and connected/connecting → **disconnect now** | D |
| PREF-43 | Network Settings, secured | Turn Preferred Protocol on | Protocol and port pickers appear. Ignored while trusted | S |
| PREF-44 | Preferred Protocol on | Change protocol | Saves its first port; protocol list rebuilt and **reconnects** if connected | D |
| PREF-45 | Preferred Protocol on | Change port | Saved only | S |
| PREF-46 | Not the current network | Forget Network | Removed, no confirmation | S |
| PREF-47 ⚠ | iOS 17+ | Forget Network | Removed, but the screen stays open (the legacy screen closes) | S |

## Anti-censorship

| ID | Setting | Options (default) | Key | Effect | Run |
| --- | --- | --- | --- | --- | --- |
| PREF-50 | Protocol Tweaks | Auto / Enabled / Disabled (Auto) | `protocolTweaksMode`, writes `circumventCensorship` and `antiCensorshipManuallyConfigured` | Auto: on only when the session recommends it (the session can flip it). Enabled: on, with a Configuration picker of server parameter sets (`unblockWgParams`, first by default). **next connect** for WireGuard and the OpenVPN proxy; the app's own API traffic only after a relaunch. Home's circumvent icon updates now. No reconnect | S, D |
| PREF-51 | Server Routing | Auto / Regular / Alternate (Auto) | `routingType` | **now**: server list refetched and session refreshed; sent with every API call; read by the tunnel health check | S |
| PREF-52 | Custom SNI Domain | text | `tlsServerName` | **next connect**, Stealth and WStunnel only. No validation | D |

## R.O.B.E.R.T.

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| PREF-60 | Any account | Open | Cached filters, then fetched. Rows "Blocking"/"Allowing". A failed fetch is silent | S |
| PREF-61 | Filter | Tap | Loading overlay, toggled on the server, rules synced, row flips. Failure sets an error that has no visible alert on iOS 17+ ⚠ | S |
| PREF-62 | — | Manage Custom Rules | Temporary web session, then the rules page in Safari | S |

Filtering is server-side: no reconnect.

## Look & Feel

| ID | Setting | Options (default) | Key | Effect | Run |
| --- | --- | --- | --- | --- | --- |
| PREF-70 | Appearance | Light / Dark (Dark); no System | `darkMode` | **now**, app-wide | S |
| PREF-71 | Background aspect ratio | Stretch / Fill / Tile (Stretch) | `aspectRatio` | **now** | S |
| PREF-72 | Disconnected / Connected background | None / Flags / Bundled / Custom (Flags) | `disconnectBackgroundEffect`, `connectBackgroundEffect`, custom paths | **now**. Bundled: Square, Palm, City, Drip, Windscribe, Abstract, Microchip. Custom: image picker, success/failure alert | S |
| PREF-73 | Connect / disconnect sound | None / Bundled / Custom (None) | `connectSoundEffect`, `disconnectSoundEffect` | Plays on the next state change. 12 bundled sounds | D |
| PREF-74 | Discreet App Icon | 11 icons | `customAppIcon` | iOS "icon changed" alert | S |
| PREF-75 | Rename Locations | Import JSON / Export (`besugo.json`) / Reset | `customLocationNames` | Lists rename **now**; alerts on each. A non-security-scoped file does nothing, no alert | S |

## Help Me

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| PREF-80 | Any | Knowledge Base / Talk to Garry / Community (Reddit, Discord) | Safari | S |
| PREF-81 | Pro | Send Ticket | Form (email prefilled, subject, message, category). Send opens a Garry URL with subject and message in Safari; **no API call; the category is unused** | S |
| PREF-82 | Any | View Debug Log | Log with a spinner; Share opens the share sheet | S |
| PREF-83 | Online | Send Debug Log | "Sending", then "Sent" or the failure alert. Ghost users send as `ghost_<userId>` | S |
| PREF-84 | Offline | Send Debug Log | Failure alert | S |
| PREF-85 | Any | Clear Debug Log → confirm | "Cleared" or "failed" alert | S |

### Advanced Parameters (test hook)

Free text, one `key=value` per line (`AdvanceParams`). Save shows a spinner for 0.5 s; a line that
isn't exactly one `=` shows an error and nothing is saved (values containing `=` are rejected, though
the reader would accept them ⚠).

| ID | Key | Effect | Run |
| --- | --- | --- | --- |
| PREF-86 | `ws-force-node=<hostname>` | **next connect** uses that server (VPN-10) | D |
| PREF-87 | `ws-use-icmp-pings=true` | Next latency run uses ICMP | S |
| PREF-88 | `ws-serverlist-country-override=<cc>` | Read only at launch; cleared at launch when disconnected | S |

These are the cheapest way for a harness to pin a server or change ping behaviour without a special
build.

## About, Refer for Data

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| PREF-90 | Any | About rows (Status, About Us, Privacy, Terms, Blog, Jobs, Licenses, Changelog) | Safari | S |
| PREF-91 | Free, not ghost | Refer for Data → Share | Share sheet "&lt;username&gt; " + invite text + App Store link; sets the shown flag so Home never auto-shows it | S |

## Identifiers this harness needs

Add once in the shared row views (`MenuEntryView` / `MenuEntryActionView`), keyed by entry and
secondary id, to cover General, Connection, Anti-censorship, Network Settings and Look & Feel:
`preferences.row.<entry>`, `preferences.<entry>.<secondary>.control`. Plus:
`preferences.action.<action>`, `alert.logout.*`; `networkOptions.row.<ssid>`,
`networkOptions.autoSecureNew`; `account.username`, `account.email`, `account.resend`,
`account.addEmail`, `account.upgrade`, `account.cancel`, `account.resetPassword`,
`account.lazyLogin`, `account.lazyLogin.code`, `account.lazyLogin.confirm`; `help.row.<row>`,
`help.sendLog.status`, `advancedParameters.text`, `advancedParameters.save`,
`advancedParameters.error`; `robert.filter.<id>`, `robert.customRules`; `viewLog.share`.

## Where to hook

`Windscribe/Features/{Preferences,General,Account,Connection,Robert,LookAndFeel,Help}/`,
`Windscribe/Modules/Preferences/**/Models/*EntryType.swift`, `Windscribe/Data/Preferences/`,
`Windscribe/Repository/{AntiCensorship,WifiNetwork,Advance,Robert Filters,LookAndFeel}/`,
`Windscribe/Managers/VPN/Utils/VPNUserSettings.swift`, `Windscribe/Managers/Protocols/ProtocolManager.swift`.
See also [`../PreferenceEntries.md`](../PreferenceEntries.md) for how entries are built (its
notification row note is out of date: PREF-14 is right).

Dead: the Screen Test row (hard-coded off), Ingress IP stack, the `firewall` setting on iOS, Robert's
refresh-error path, Send Ticket's category.
