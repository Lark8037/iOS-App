# 08 · App lifecycle

What the user gets when the app goes to the background, comes back, is killed, the device reboots,
the app updates, or the network changes. Cold launch is in [01](01-launch-and-session.md); the VPN
side of the same events is in [VPN_CONNECTION.md](../VPN_CONNECTION.md).

Nearly all of this is **device** work, because the interesting cases have a tunnel running. The
decisions (when to test, when to repair, when to log out) are **U** in `LifecycleManagerTests`.

## Foreground

Runs on every activation, including after a system alert or Control Center closes.

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| LIFE-01 | Permission granted | Activation | Push registration again (PUSH-02) | D |
| LIFE-02 | Kill switch on, VPN disconnected, network not trusted | Activation | A disconnect runs to release the block, so the device has internet | D |
| LIFE-03 | Connected, warm foreground | Activation | Connectivity test: fetch the IP through the tunnel | D |
| LIFE-04 | Connected, cold launch | Activation | Waits up to 5 s for the VPN state, then only the test (no kill-switch cleanup) | D |
| LIFE-05 | Test fails, still connected, not connecting or disconnecting | — | Server marked failed (not for hydra), location validated; reconnect to the same location (or its replacement) with the same protocol on another server, stopping the dead tunnel first. If validation fails: failed servers cleared, disconnect | D |
| LIFE-06 | Test fails after the user disconnected or changed location | — | Nothing (#1248) | D |
| LIFE-07 | — | Activation | The launch's session-recovery check (LCH-05/06), otherwise session refresh | U |
| LIFE-08 | Online | Activation | Anti-censorship and server config refreshed; news if an hour passed | U |
| LIFE-09 | Pending quick action / URL / activity | Activation | Handled ([07](07-outside-the-app.md)) | S |
| LIFE-10 | Forced update pending | Activation | "Update Required" again | S |
| LIFE-11 | Last good protocol older than 12 h | Activation | Forgotten | U |
| LIFE-12 | Home | Every 60 s while Home exists | Session refresh | U |

## Background and kill

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| LIFE-13 | Connectivity test running | Background | Cancelled, so a suspended test isn't read as "no internet" (#1238). The next foreground tests again | D |
| LIFE-14 | Any | Background or terminate | Networking library settings saved | U |
| LIFE-15 | Connected | Kill the app (swipe away) | The tunnel keeps running (iOS owns it). Reopen: Home reads the state from iOS, shows Connected, LIFE-04 runs. No other restore | D |
| LIFE-16 | Connected, tunnel dead (e.g. the server stopped answering) | Reopen after a kill | LIFE-05 repairs it, or disconnects (#1249) | D |
| LIFE-17 | Connected | Reboot | No app code runs; iOS on-demand reconnects (VPN-55) | D |
| LIFE-18 | Connected | App update installed | Tunnel stops; next launch resets profiles: Disconnected, auto-connect off (LCH-07) | D |

## Network changes

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| LIFE-19 | App in background | Network changes | Only the tunnel and iOS on-demand react | D |
| LIFE-20 | App in foreground | Network changes (1.5 s debounce) | Networking library told; internet check; Wi-Fi saved; network name refreshed; protocol list refreshed (type change wipes failover history) | D |
| LIFE-21 | Connected, foreground | The app thinks it's offline after a 0.5 s recheck | Disconnect and "No internet" alert | D |
| LIFE-22 | Connected | New Wi-Fi with a different preferred protocol | Reconnect (VPN-46) | D |
| LIFE-23 | — | Low Data Mode or expensive network | Nothing: no handling | — |

## Where to hook

`Windscribe/SceneDelegate.swift`, `Windscribe/Managers/Window/SceneLifecycleHandler.swift`,
`Windscribe/Managers/Lifecycle/LifecycleManager.swift` (`appEnteredForeground`,
`appEnteredBackground`, kill-switch check, `testConnectivity`),
`Windscribe/Managers/Connectivity/ConnectivityManager.swift`. Tests:
`WindscribeTests/Managers/LifecycleManagerTests.swift`. The #1249 router recipe (dead tunnel on
demand) is in the engine test plan.
