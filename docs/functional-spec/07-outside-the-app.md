# 07 · Outside the app

Ways the user reaches the app, or the VPN, without opening Home: push notifications, the URL scheme,
config files, home-screen quick actions, the widget, Shortcuts and Siri. There are no universal
links, Control Center controls or Live Activities.

Anything that changes the VPN needs a **device**. The entry points themselves can be driven on the
simulator with `simctl push` / `simctl openurl` / drag-and-drop.

## Push notifications

Payload keys: `type`, `promo_code`, `pcpid`.

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| PUSH-01 | Permission not granted | — | No registration. It's asked only through the push primer (POP-17) or Preferences → General (PREF-14) | S |
| PUSH-02 | Permission granted | App becomes active | Registers again; the token goes to the server with a session update. Success saves `registeredForPushNotifications`; failure retries next time | D |
| PUSH-03 | Any state | `user_downgraded` arrives | Session refresh | S |
| PUSH-04 | Connected | `user_expired` arrives | Disconnect, then session refresh | D |
| PUSH-05 | App in foreground | `promo` arrives | Upgrade opens **without a tap** (300 ms debounce) with the promo code; the banner still shows | S |
| PUSH-06 ⚠ | Any | **Tap** any push, of any type | Upgrade opens; a known type is also handled. Its `pcpid` goes with the next notices request | S |
| PUSH-07 | Background / silent push | Arrives | Same handling, plus all widgets reload | D |

Simulator: `xcrun simctl push <udid> <bundle> payload.json` with
`{"aps":{"alert":"x"},"type":"promo","promo_code":"X","pcpid":"Y"}`.

## URL scheme, files, quick actions

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| URL-01 | Logged in, warm | Open `com.windscribe://<anything>` | Connects. Host and path are ignored | D |
| URL-02 ⚠ | Logged in, banned or out of data | Open the connect URL | Skips the eligibility popups the connect button shows; only the connect's own error handling | U, D |
| URL-03 | Logged in | Open a URL containing "disconnect" anywhere | Disconnects | D |
| URL-04 ⚠ | Cold launch | Open a URL or a config file | Handled on first activation with **no login check**; a config file **connects** instead of being imported | U |
| URL-05 | Logged out, warm | Any URL, file or quick action | Ignored | S |
| URL-06 | Logged in, warm | Open a `.ovpn` / `.conf` | Imported; Home switches to Custom Config. Failure → "Error" alert | S |
| URL-07 ⚠ | Logged in | Quick action "Network Security" | Asks for location permission, waits for the popup to close, then opens Network Security. **If permission is already granted there's no popup and the screen never opens** | S |
| URL-08 | Logged in | Quick action "Notifications" | News feed (and maybe Refer a friend, POP-21) | S |
| URL-09 | iOS &lt; 17 | Continue the donated connect / disconnect activity | Connects / disconnects | D |

## Widget

Small and medium. It reads the location from shared storage (written on every VPN status change) and
the live status from the system VPN profile.

| ID | Given | Then | Run |
| --- | --- | --- | --- |
| WID-01 | Connected | Blue gradient, green "ON", city and nickname, flag background, filled ring. iOS 17+: the button disconnects | D |
| WID-02 | Connecting, reasserting or disconnected | "OFF", hollow ring. iOS 17+: the button connects (WID-05) | D |
| WID-03 | No VPN profile (never connected, or after logout) | "Configure using Windscribe.", blank names, Canadian flag | S |
| WID-04 | Location never saved | The placeholder "Toronto / The 6 / OFF", whatever the state | S |
| WID-05 | iOS 17+ | Tap the button → runs the Connect or Disconnect intent (INT-02…INT-05) | D |
| WID-06 | iOS &lt; 17, or tap outside the button | Opens the app; no deep link | S |
| WID-07 | After logout | Still shows the last location (its keys aren't cleared) | S |

Reloads: on every app status change, every OpenVPN tunnel event, WireGuard tunnel start, the
intents, and background pushes.

## Shortcuts and Siri

Three App Intents: "Show connected location", "Connect to VPN", "Disconnect from VPN". All need the
device unlocked; replies are hard-coded English ⚠.

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| INT-01 | No VPN profile, or profile invalid | Connect | "Sorry, something went wrong while trying to connect, please check the Windscribe app." | S, D |
| INT-02 | Already connected | Connect | "Connection request to the VPN was successful." | D |
| INT-03 | Disconnected | Connect | Turns on auto-connect and starts the **last saved profile as is** (no new server, no retry, no account or privacy checks). Waits ~10.5 s: success message, or "Sorry, VPN is taking too long to connect…". On success pins the saved IP unless a custom config | D |
| INT-04 | Disconnected / disconnecting / invalid | Disconnect | Reports success, does nothing | D |
| INT-05 | Connected | Disconnect | Turns auto-connect off, stops the tunnel, waits ~5.5 s: "Disconnect request of the VPN was successful." or "Sorry, something went wrong while trying to disconnect…" | D |
| INT-06 | Connected, location saved | Show location | Fetches the public IP: "You are connected to &lt;city&gt;, &lt;nick&gt; and your IP address is &lt;ip&gt;." | D |
| INT-07 | Not connected | Show location | "You are not connected to VPN. Your  IP address is &lt;ip&gt;." (double space in the source); IP fetch fails → "Sorry, something went wrong while trying to get your connection state…" | S |
| INT-08 ⚠ | Legacy SiriKit | Show location, no saved location | Returns failure (differs from the App Intent). Its Info.plist still lists Connect and Disconnect intents that have no handler | S |

The app learns about an intent connect only through the VPN status change: no sounds, counters,
failover or connectivity test.

## Identifiers this harness needs

Widget and intents are driven through the system (Shortcuts app, widget gallery); no in-app
identifiers. For the widget, `widget.connect` on the button helps UI tests that tap it.

## Where to hook

`Windscribe/Managers/PushNotification/PushNotificationManagerImpl.swift`,
`Windscribe/Models/PushNotificationPayload.swift`, `Windscribe/Managers/Window/SceneActionHandler.swift`,
`Windscribe/Managers/Window/SceneLifecycleHandler.swift`, `Windscribe/Managers/Lifecycle/LifecycleManager.swift`
(`handlePendingURL`), `Windscribe/Managers/LocationPermission/LocationPermissionManager.swift`,
`HomeWidget/HomeWidget.swift`, `AppIntents/Intents/{Connect,Disconnect,ShowLocation,IntentCommon}.swift`,
`AppIntents/ShortcutProvider.swift`, `SiriIntents/`.

Dead: `SiriIntents/VPN Managers/*.swift` (not in the project); the Info.plist `NSUserActivityTypes`
doesn't list the connect/disconnect activities that are donated on iOS &lt; 17.
