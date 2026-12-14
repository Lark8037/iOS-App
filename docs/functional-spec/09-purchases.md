# 09 · Upgrade and purchases

The upgrade screen, buying a plan, restoring, promo codes, and what changes afterwards. There's no
`.storekit` file in the repo, so a real purchase needs a sandbox Apple account on a **device**, and
the server may reject sandbox receipts (4007). Layout, plan loading and failure paths work on the
**simulator**. Verification logic is **U** (`ReceiptVerificationServiceTests`,
`PlanUpgradeViewModelRestoreTests`).

## Opening the upgrade screen

From: Home's free footer, a locked location or favourite, connect errors (upgrade required, account
expired), the Out-of-data and Pro-expired popups, Account (with a promo if one is active), the Ghost
Account screen (Pro ghost), a news promo button, or a promo push.

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| PAY-01 | Free | Open Upgrade | Plans from the API (with the promo if any), then StoreKit products. A discounted plan → one promo plan view; otherwise monthly and yearly cards, the first selected | S |
| PAY-02 | Some products missing from StoreKit | Open | "Unable to connect to app store services. Please try again." | S |
| PAY-03 | StoreKit fails or returns none | Open | "Failed to load products. Check your internet connection and try again." | S |
| PAY-04 | Plans API fails or empty | Open | Spinner stops, no message ⚠ (part of PAY-09) | U |
| PAY-05 | Promo push / news promo | Open | The promo sticks for the rest of the launch | U |

## Buying

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| PAY-06 | Plan selected | Subscribe → approve | Receipt verified (3 tries, 5 s apart, then a session update), `pcpid` posted if any, session refresh. "You're all set" alert → "Welcome to Windscribe Pro!" screen (Share, Start using Pro) → closes Upgrade | D |
| PAY-07 | Ghost account | Purchase done | Account setup opens instead of returning ([02](02-welcome-and-auth.md) AUTH-39) | D |
| PAY-08 | — | Cancel the App Store sheet | Silent | D |
| PAY-10 | — | Verification fails | Receipt saved, retried at next launch (3 tries); alert with the server message. Codes: 4004 can't upgrade, 4006 Apple verification, 4007 sandbox receipt, 4008 missing transaction | U, D |
| PAY-11 | — | Other StoreKit error | "Failed to complete transaction." / "Something went wrong. Please try another payment method or contact our customer support." | U |
| PAY-12 | Payments disabled (Screen Time) | Subscribe | "Failed to complete transaction." | D |
| PAY-09 ⚠ | — | Verification throws an unexpected error type; or Subscribe with no plan; or empty plans | The spinner never clears | U |

## Restore

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| PAY-13 | Apple ID with a past purchase | Restore | Each original transaction verified once; waits for the session; succeeds only if the account is now Pro | D |
| PAY-14 | Nothing verified, or not Pro after | Restore | "Failed to restore transaction." (or the first error) | U |
| PAY-15 | Restore fails | Restore | "No network", "Unknown error" or "No valid transaction found to restore." | U |

## Afterwards

| ID | Change | Then | Run |
| --- | --- | --- | --- |
| PAY-16 | Free → Pro | PRO badge, all locations unlocked, footer gone, credentials renewed, WireGuard keys re-registered on the next connect ([01](01-launch-and-session.md) SES-11). A running tunnel can drop in the window before shared storage updates (impact map coupling 2) | D |

## Identifiers this harness needs

`upgrade.close`, `upgrade.restore`, `upgrade.plan.monthly`, `upgrade.plan.yearly`,
`upgrade.plan.promo`, `upgrade.subscribe`, `upgrade.success.share`, `upgrade.success.start`.

## Where to hook

`Windscribe/Modules/PlanUpgrade/`, `Windscribe/Managers/Payment/InAppPurchaseManager+Observer.swift`,
`Windscribe/Managers/Payment/ReceiptVerificationServiceImpl.swift`,
`Windscribe/Repository/MobilePlan/MobilePlanRepositoryImpl.swift` (cached plans are used when the API
fails).
