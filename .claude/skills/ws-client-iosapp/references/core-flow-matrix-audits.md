# iOS/tvOS core-flow matrix audits

Use this procedure when validating a product-flow matrix, QA inventory, Notion table, or parity checklist against `ws/client/iosapp`.

## Audit contract

1. Pin the exact repository SHA and preserve the source matrix before evaluating it.
2. Enumerate every row in every requested cluster; report the row count so omissions are detectable.
3. Evaluate iOS and tvOS independently with one of: **Exists**, **Does not exist**, **Ambiguous/partial**, or **OS-managed**.
4. For each positive verdict, trace the user-reachable path:
   - target UI/control;
   - router or presentation path;
   - view model action;
   - shared manager/repository/API/system call.
5. For each negative verdict, cite the closest implementation and explain the missing link. Absence of a target UI consumer is decisive even when a shared method exists.
6. Produce separate lists for `x -> blank`, `blank -> x`, and rows that should be renamed or split.
7. Review the platform stub lists after the existing-row audit and propose only flows that fit the named clusters.

## Evidence rules and common traps

- **Shared code is not automatically a flow on both targets.** Confirm target membership and a user-reachable iOS/tvOS call path.
- **A dormant method is not a user flow.** Example pattern: a restore or web-session method in a shared/tvOS view model without a button or router action is `Does not exist` at the product-flow level.
- **A publisher without a consumer is not surfaced behavior.** Check that the target controller/view subscribes to update/error/navigation triggers.
- **Rendering a URL is not opening a link.** A support popup that only displays a URL does not satisfy “Open support/knowledge base.”
- **Use exact nouns.** Pull-to-refresh that reloads latency/static-IP data does not prove standard location-inventory refresh. Rename the row rather than over-crediting it.
- **Split overloaded StoreKit rows.** Distinguish:
  - start/cancel/complete purchase;
  - restore purchases with an actual target UI control;
  - retry a receipt whose backend verification failed;
  - recover unfinished StoreKit queue transactions;
  - handle `.deferred` transactions;
  - deduplicate verification by Apple transaction ID.
  A pending-receipt retry does not by itself prove unfinished/deferred transaction recovery.
- **Treat backend-provided categories carefully.** A generic ROBERT filter toggle does not prove a permanently available ad-specific filter. Prefer a dedicated “Configure ROBERT filters” row unless the live contract proves the category.
- **OS-owned flows remain explicit.** App installation, App Store update installation, VPN permission sheets, and StoreKit purchase sheets should be marked `OS-managed`, with the app-owned handoff separately verified.
- **Do not infer manual Settings flows from automatic lifecycle behavior.** Name automatic update checks and prompts as such.

## High-value source anchors

Reverify at the current head; these paths are orientation points, not immutable proof:

- Auth/session startup: `Windscribe/Managers/Window/WindowSetupService.swift`, tvOS `WindscribeTV/Composition/TVWindowSetupService.swift` on `neo-5.0` (`WindscribeTV/Dependencies/TVWindowSetupService.swift` on `main`), `Windscribe/Managers/Session/SessionManager.swift`.
- Keychain persistence/reinstall migration: `Windscribe/Data/KeyChainDatabase/SessionKeychainStore.swift`, `Windscribe/Repository/Migration/MigrationRepository.swift`.
- iOS auth UI: `Windscribe/Features/Authentication/` (plus legacy `Windscribe/Modules/Authentication/` on `main` only).
- tvOS auth UI: `WindscribeTV/Features/` on `neo-5.0`; `WindscribeTV/UI/Authentication/` on `main` only.
- iOS preferences/help/account: `Windscribe/Features/Preferences/`, `Windscribe/Features/Help/`, `Windscribe/Features/Account/`.
- tvOS preferences/help/account: `WindscribeTV/Features/` on `neo-5.0`; `WindscribeTV/UI/Preferences/` and `WindscribeTV/UI/Popups/` on `main` only.
- Connection/location UI: iOS `Windscribe/Features/Home/iOS/` + `Windscribe/Features/Home/Shared/` on `neo-5.0` (`Windscribe/ViewControllers/MainViewController/` exists only on `main`); tvOS `WindscribeTV/Features/` on `neo-5.0` (`WindscribeTV/UI/Main/`, `WindscribeTV/UI/ServerList/` on `main` only).
- VPN permission/configuration: `Windscribe/Managers/VPN/Utils/ConfigurationsManager*.swift`.
- StoreKit: `Windscribe/Managers/Payment/`, iOS `Windscribe/Features/PlanUpgrade/` on `neo-5.0` (`Windscribe/Modules/PlanUpgrade/` on `main`), tvOS `WindscribeTV/Features/` on `neo-5.0` (`WindscribeTV/UI/Popups/Upgrade/` on `main` only).

## Deliverable shape

Lead with a compact correction summary, then provide the exhaustive row table. Each row should contain both platform verdicts and repo-relative path/symbol citations. End with proposed new rows and a scope note identifying which claims still require physical-device validation (Network Extension permission/tunnel behavior and StoreKit system sheets). Do not mutate Notion or source unless explicitly asked.
