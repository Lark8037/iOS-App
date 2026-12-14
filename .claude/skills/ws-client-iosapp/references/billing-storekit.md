# StoreKit, billing, and idempotency

Purchase, restore bursts, pending retry, and app restart can submit duplicate verification for the same Apple transaction. Current `main` has `ReceiptVerificationServiceImpl`, which serializes restore verification and rejects concurrent normal verification by transaction ID; do not claim there is no central verifier. Remaining audited gaps were narrower: pending verification used separate actor state and could overlap normal verification, successful transaction IDs were not retained as a process-lifetime verified set, and purchase/restore entry points lacked operation single-flight guards. Full app-receipt `appleData` is not a unique transaction key; backend idempotency still keys on Apple transaction identity.

Sandbox readiness spans app wiring, backend verification and real-device sandbox accounts. Never log receipts, transaction data, Apple account details, or customer identifiers.

## Wiring a SwiftUI purchase screen to StoreKit 2

When a StoreKit 2 payment service lands underneath an older feature branch, re-trace the consumer instead of repairing a temporary StoreKit 1 adapter to match renamed legacy methods. Hydrate the latest shared branch first: teammates may already be converting dependencies, and stale constructor/composition code is not authoritative.

Before adding a capability, inventory every view-model dependency and search `Windscribe/Services/Protocols/`. Prefer an existing narrow protocol and extend it only when the operation fits that capability; do not create a feature-specific protocol by default. Update the SwiftUI `Screen`, environment composition, and all test constructors in the same commit—a view-model migration is incomplete if composition still injects raw `APIManager`, `Preferences`, `SessionManager`, `UserSessionRepository`, or `PushNotificationManager` values.

The intended Plan Upgrade seam is:

- `PlanUpgradeManaging` loads backend `MobilePlanModel` records.
- `StoreKitProductProviding.fetchProducts(for:)` asks StoreKit 2 for matching products and fills the shared `InAppPurchaseServicing` product cache.
- The view model purchases by selected product ID through `InAppPurchaseServicing.purchase(productID:)`; it does not retain `SKProduct`, use `SKPaymentQueue`, or own a delegate.
- `InAppPurchaseServicing` owns backend verification, keyed retry persistence, and `Transaction.finish()`. The view model consumes success/failure outcomes; it does not manipulate raw receipt preferences or call `ReceiptVerificationService` directly.
- Explicit restore uses `restoreAndVerifyPurchases()`, which resolves the current verifier inside the payment service, performs App Store sync/entitlement reconciliation, finishes verified transactions, and queues every backend-failed payload.
- Adjacent feature behavior uses existing capability surfaces: `PushNotificationManaging` for saved-promo lookup, `AccountManaging` for session refresh and account-side billing attribution, `SessionProviding` for session reads, and `LogStoring` for logging.

Handle purchase outcomes as distinct lifecycle states:

1. **Verified:** call the payment service’s verify-and-finish lifecycle. It backend-verifies, clears only that transaction ID from pending retry state, and finishes the StoreKit transaction. Only after it reports success should the view model post any PCP ID and refresh the account/session.
2. **Backend verification failure:** the payment service durably enqueues the generic verification payload by transaction ID *before* finishing and reports failure. The view model does not refresh the session; the next-launch verifier owns retry.
3. **Unverified StoreKit transaction:** do not send it to the backend, persist it as trusted purchase evidence, finish it, or grant access.
4. **Pending / user-cancelled:** do not verify or finish. Keep them distinct from hard errors; pending should keep purchase UI disabled and later complete through the central transaction listener.
5. **Restore:** refresh the session only when at least one restored transaction was backend-verified. Persist every backend-failed transaction, not only the first, before intentionally finishing those transactions.

Backend verification success is not yet entitlement convergence. After purchase or restore verification, re-read the authenticated account and enter UI success only when the expected paid entitlement is present. If the account remains Free, surface a bounded restore/review failure; do not show success, clear durable retry state, or imply that the purchase was attached.

When auditing a field report such as “All set / Start using Pro” followed by a Free account, inspect both active implementations rather than assuming a StoreKit migration fixed it:

- legacy `InAppPurchaseManager+Observer` → receipt verification → `PlanUpgradeViewModel.upgrade()`;
- StoreKit 2 `restoreAndVerifyPurchases()` → Plan Upgrade view-model refresh/presentation.

A view model that sends `.success` after `updateSession()` throws, or that never checks refreshed `isUserPro` / `isPremium`, contains a source-proven false-success path. Product/review language such as “preserve purchase success even if session refresh fails” is incompatible with entitlement recovery: campaign attribution may be optional, but session refresh and paid-state readback are not. Fix ordinary shipped behavior on `main` and carry it forward; a Neo-only StoreKit 2 MR does not repair the released legacy path.

### Binding a field report to shipped source when the exact build is absent

Do not call a current-`main` defect customer-proven when the ticket omits app version/build. Establish the strongest bounded source statement instead:

1. Query Apple's public iTunes Lookup endpoint for the app's currently offered version and release date. Treat storefront metadata as mutable and as the offered version, not proof of what the customer installed.
2. Locate the repository commit that set that marketing version (`git log --all -S'MARKETING_VERSION = <version>' -- <xcconfig>`). A version-bump commit is a source candidate, not automatically the archive SHA.
3. Compare blob IDs for the complete restore chain at that candidate and current `main` with `git rev-parse <ref>:<path>`—normally the StoreKit observer/payment service, receipt verifier, and Plan Upgrade view model/presenter. Identical blobs prove the audited source path was unchanged across those refs even when branch ancestry is non-linear or release branches were squash/rebased.
4. If the false-success branch exists in those identical blobs, report **source-backed and compatible with the field report**. Without the customer's exact build or runtime logs, do not claim that branch executed for that customer.
5. Keep provider/backend ownership separate. Client source can prove it presents success without entitlement convergence; it cannot prove why backend verification returned success for the specific transaction.

This technique is preferable to inferring shipment from stale local tags. Refresh tags first, but use storefront metadata plus immutable source blobs when release tags are absent or incomplete.

`Transaction.updates` and `Transaction.unfinished` are processing inputs, not logging hooks. Verified updates must run the same verify → clear-by-ID or persist-on-failure → finish lifecycle used by direct purchase. Without this, an approved pending purchase or next-launch unfinished transaction can remain paid but never unlock the account.

The retry store must be a serialized queue keyed by transaction ID, with backward decoding for the original single-payload format. A global slot plus unconditional `clear()` lets transaction B erase or overwrite transaction A after A has already been finished. Update legacy iOS and tvOS consumers too: successful StoreKit 1 verification must clear its own transaction ID rather than the entire queue.

Use one transaction-ID dedupe boundary for direct, restore, and pending-retry verification. Separate pending-verification state can overlap normal verification of the same transaction. A container-scoped StoreKit listener also must not retain a stale user-scoped `ReceiptVerificationService` across logout/login; resolve the current verifier lazily at verification time.

Use one operation-level single-flight guard across purchase and restore, not independent flags that permit them to overlap. Disable the subscribe CTA while either operation runs. Prefer async view-model actions (`start`, purchase, restore) invoked from SwiftUI with `Task { await ... }`; this makes the real observable lifecycle directly testable without continuation polling.

## SwiftUI purchase-result presentation

Keep purchase presentation ownership in the SwiftUI feature rather than routing successful StoreKit 2 work back through the legacy UIKit Plan Upgrade controller. Model it explicitly in the view model as `idle`, `loading`, `success`, and `error` (success may retain account context such as ghost status for dismissal/routing decisions):

- Set `loading` before purchase or restore and use one operation guard. Disable both Subscribe and Restore while the operation is active; a StoreKit `.pending` outcome should continue to disable purchase actions even after the spinner stops.
- Convert purchase, restore, backend-verification, campaign-attribution, and session-refresh failures into observable error state. Logging alone is not user-visible behavior.
- Enter `success` only after the payment service reports verification/finish success and account/session refresh completes. If optional billing attribution fails, still refresh the session so the paid account is not left stale, then surface the attribution failure instead of silently claiming full success.
- Drive SwiftUI `.alert` and `.fullScreenCover` bindings directly from that state. Dismissing an error returns to `idle`; dismissing the success UI should clear state and close the Plan Upgrade flow.

For a minimal-drift migration, wrap the existing `UpgradeSuccessViewController` in `UIViewControllerRepresentable` and present its navigation controller full-screen. Do not import Combine into the Neo SwiftUI feature merely to subscribe to the legacy controller's publisher: add a small closure callback to the legacy controller while preserving its existing publisher for old callers. Disable interactive dismissal when the success controller owns a Start/Close completion contract.

Focused regression coverage should prove:

- backend plans are passed to the StoreKit 2 product provider;
- the view model sends the selected product ID to StoreKit, delegates verified transactions to the payment service lifecycle, records billing attribution through the account capability, and refreshes the account only after verification success;
- payment-service tests prove a successful purchase clears only its own retry record and preserves unrelated queued payloads;
- backend failure persists before finish and does not refresh the account/session;
- unverified transactions are neither backend-verified nor finished;
- pending keeps the purchase action disabled until StoreKit resolves it;
- retry storage preserves and clears payloads by transaction ID;
- successful restore refreshes session, while every backend-failed restore payload is retained.

SwiftUI `@Entry` defaults are synthesized in a nonisolated context. When the default adapter is `@MainActor`, make its initializer `nonisolated` when construction only stores dependencies; do not widen the entire capability protocol merely to silence the macro diagnostic. CI traces can bury this actionable compiler error among many Swift-concurrency warnings, so extract the exact diagnostic around changed file paths before touching unrelated Sendability code.

After deleting a temporary adapter, remove its environment entry plus PBX file/build/source references. On migration-heavy branches, inspect the exact-head CI trace: compile failures such as delegate-conformance drift or a renamed restore method often prove the old adapter is now the wrong ownership seam rather than something to patch back into compatibility.
