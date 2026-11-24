# 06 · News feed and popups

The news feed (called Notifications in places), the unread badge, every popup with its trigger and
buttons, update prompts, and the small extras (shake for data, refer a friend). Almost all of it runs
on the **simulator**.

**Reaching popups in a harness:** most popups need a server state. The debug Screen Test menu opens
11 of them directly but is hard-coded off ([README](README.md#debug-hooks)); turning it on in a test
build is the cheapest route. Otherwise seed the session in **U**.

## News feed

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| NEWS-01 | Logged in, online | Cold launch | Notices fetched (with the last promo push's `pcpid`, if any), saved locally | U |
| NEWS-02 | Logged in | Foreground | Fetched only if an hour has passed since the last fetch. The very first foreground ever only stores the time | U |
| NEWS-03 | Home | Tap the logo, PRO badge, unread dot or the area around them; or the "Notifications" quick action | Full-screen "News Feed" with an X. Always calls the API, never shows the cache alone | S |
| NEWS-04 | News Feed | Opens | The 5 newest notices: title (2 lines), date, chevron. The newest unread one is expanded and marked read | S |
| NEWS-05 | News Feed | Tap a row | Expands / collapses; several can be open; expanding marks it read. Nothing is ever unread again | S |
| NEWS-06 ⚠ | Newest notice has `popup` and is unread | Notices arrive | The feed opens by itself. The first non-empty check after launch is skipped as stale, so **a fresh install never auto-opens it** | U |
| NEWS-07 | Notice with an `action` (promo) | Tap the action button | Upgrade with its promo code and `pcpid`, even for Pro users | S |
| NEWS-09 | Notice with an `ncta` link in its HTML | Tap the button | In-app Safari. A URL that can't open does nothing (log only) | S |
| NEWS-08 ⚠ | VPN connecting or disconnecting | Open the feed and the fetch fails 3 times (1 s apart) | **The spinner never stops** | U |
| NEWS-10 | API error or empty | Open | "Sorry, we couldn't load your news feed!…" | S |
| NEWS-11 | Unread notices among the 5 newest | — | The count on Home's green dot and the app icon badge; hidden at 0. Recomputed when notices or read state change | S |

## Account status popups

One popup view, three variants. Each shows at most once per Home lifetime from a session update, and
again on every connect attempt that it blocks. See [01](01-launch-and-session.md) SES-08–SES-10.

| ID | Variant | Trigger | Buttons → outcome | Run |
| --- | --- | --- | --- | --- |
| POP-01 | Banned | Session `status = 3` | Close → dismiss | U |
| POP-02 | Out of data | `status = 2` | Upgrade → Upgrade sheet; Back → dismiss. Shows the reset date | N |
| POP-03 | Pro expired | Old session Pro, new not | Renew Plan → Upgrade; Back → dismiss. Skipped when POP-01/02 showed in the same update | U |

## Connection popups

| ID | Popup | Trigger | Buttons → outcome | Run |
| --- | --- | --- | --- | --- |
| POP-05 | Privacy ("Your Privacy Is Important") | First Home with privacy not accepted; or a connect blocked by it | Accept only (no decline): saves acceptance, sets **Auto** mode, sets this network's preferred protocol to the suggested one (WireGuard 443 by default). If it blocked a connect, connects | S |
| POP-06 | Protocol switch (failure) | Failover countdown ([VPN_CONNECTION.md](../VPN_CONNECTION.md) VPN-34) | Pick a protocol → connect with it; Cancel → disconnect (if connected: just dismiss) | D |
| POP-07 | Protocol switch (change) | Tap the status row while connected | Pick → reconnect. Picking the connected one opens "Set as preferred" unless it already is | D |
| POP-08 | Connection result: connected | Failover connect succeeded, network has no matching preferred protocol | Set as Preferred → saved for this network; Cancel | D |
| POP-09 | Connection result: all failed | Every protocol failed (disconnects first) | Send Debug Log (sending → sent / failed); Cancel | D |
| POP-10 | Connection result: Manual failed | Manual mode failure | Switch to Auto → Auto + reconnect; Cancel → disconnect | D |
| POP-11 | Enter credentials | Custom config needs credentials | Username, password, name, save toggle. Submit saves; when not editing, selects and connects | S |
| POP-12 | Location under maintenance | Tap a location / favourite / static IP that's down | Check Location Status → status page; Back | N |
| POP-13 | Could not pin IP | Pin from the IP menu, or auto-pin after connect, fails | Check Location Status; Back (for pin also skips the pin on the next connect once) | D |
| POP-14 | Could not rotate IP | Rotate fails or the IP didn't change | Check Location Status; Back | D |
| POP-15 | Location permission | Tap an unknown network, the Network Security quick action, or precise location off | Allow → iOS prompt, or Settings if denied before. Closes by itself once allowed | S |
| POP-16 | No internet (alert) | Connect while offline | OK | S |

## Prompts after connecting

Counted by successful, tested connects (`connection-count`, reset to 0 on logout).

| ID | When | Then | Run |
| --- | --- | --- | --- |
| POP-17 | Count reaches exactly 2 | "Stay Protected" push primer: Turn Notification On → iOS prompt, then push registration; Cancel. Never again either way | D |
| POP-18 | Count reaches 5 | Siri "Add shortcut" sheet (show location intent on iOS 17+) | D |
| POP-19 | Count is a multiple of 3, not prompted for 90 days, ≥ 50 MB used, ≥ 1 day since login, status active | App Store review sheet; if none appears within 0.5 s, "Rate Us!" alert (Rate Windscribe → App Store; Maybe Later). Timestamps saved either way | U, D |

## Update prompts

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| POP-22 | Logged in, online, no check for 24 h | Cold launch | Update check | U |
| POP-23 | Optional update, not prompted for 7 days, news feed didn't auto-open this launch | — | "Update Available" (Update Now → App Store; Update Later) | S |
| POP-24 | Forced update | — | "Update Required", Update Now only; shown again on every activation; the next cold launch checks again | S |

## Extras

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| POP-25 | Home, any account | Shake 3 times within 10 s | Shake for Data intro: Start Shaking, "I hate free stuff" (dismiss), View Leaderboard | S |
| POP-26 | Game | Start | 60 s countdown; background blue → orange at 25 s → red at 5 s; shakes counted from the accelerometer with haptics; I Quit dismisses | D |
| POP-27 | Game over | — | Beat the local best → "New High Score!", saved and sent, server message shown; else "Not Bad!". Try Again / View Leaderboard / Leave | D |
| POP-28 | Leaderboard | Open | From the API; on error an empty list (log only) | S |
| POP-21 ⚠ | Free, not ghost, registered &gt; 30 days, profile active, never shown | "Notifications" quick action | The news feed **and** Refer a friend are pushed (the only automatic trigger for it) | S |

## Identifiers this harness needs

`news.close`, `news.row.<id>`, `news.row.<id>.action`, `news.error`; `popup.accountStatus.primary`,
`popup.accountStatus.secondary`; `privacy.accept`; `protocolSwitch.*` and `protocolResult.*` (see
[VPN_CONNECTION.md](../VPN_CONNECTION.md#18-testing-it)); `credentials.username`, `credentials.password`, `credentials.name`,
`credentials.save`, `credentials.submit`; `maintenance.status`, `maintenance.back`;
`bridgeFailed.status`, `bridgeFailed.back`; `locationPermission.allow`; `pushPrimer.enable`,
`pushPrimer.cancel`; `shake.start`, `shake.dismiss`, `shake.leaderboard`, `shake.quit`,
`shake.retry`, `shake.leave`.

## Where to hook

`Windscribe/Modules/News Feed/`, `Windscribe/Repository/Notifications/NotificationRepositoryImpl.swift`,
`Windscribe/Managers/HTMLParser/HTMLParser.swift`, `Windscribe/Modules/Popup/**`,
`Windscribe/Router/PopupRouter.swift`, `Windscribe/Router/RouteIDs.swift`,
`Windscribe/Managers/AppReview/AppReviewManager.swift`,
`Windscribe/Repository/CheckUpdate/CheckUpdateRepositoryImpl.swift`,
`Windscribe/Repository/ShakeData/`, `Windscribe/Managers/ReferAndShareManager/`. Existing tests:
`NotificationRepositoryTests`, `AppReviewManagerTests`.

Dead: `Notifications.checkForNotifications` is observed but never posted; the main view model's shake
stubs; the game's `handleShake`.
