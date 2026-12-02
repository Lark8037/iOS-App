# Neo iOS composition ownership simplification

Applies to `neo-5.0` (Swinject retired; `main` still uses Swinject). The approved ownership model, root shape and service placement are in `docs/neo/plans/ios-composition-simplification.md`, `AGENTS.md` › Dependency injection — manual composition, ND-015 and ND-016. This file keeps the details those docs don't cover. Live source wins.

Pass the ownership object once. When `UserScope` already receives `CoreGraph`, read core-owned dependencies from `core`; do not also thread those same properties as initializer arguments. Repository/manager/service naming does not decide lifetime; runtime behavior does.

## Delegate access

`AppDelegate` owns `IOSCompositionRoot`, so a pass-through `AppDelegateDependencies` value adds no construction boundary. Use computed access so logout reads the replacement scope:

```swift
private var logger: FileLogger { compositionRoot.core.logger }
private var apiManager: APIManager { compositionRoot.userScope.apiManager }
private var sessionManager: SessionManager { compositionRoot.userScope.sessionManager }
```

`SceneDelegate` may retain process-lifetime handlers obtained from the app-owned root. It must read user services dynamically or receive a narrow current-service closure. Remove `SceneDelegateDependencies` when it only mirrors root properties.

A dependencies value is justified only when it is the real constructor input for an independently constructed consumer, not merely to shorten property access.

## Current-user access

Do not mirror every service through a `CurrentUserScopeProvider`. That creates another service directory and another update point.

Preferred forms:

- delegates and the root read `compositionRoot.userScope` directly;
- composition builders read `userScope` directly rather than introducing a `let current = userScope` alias unless a proven publish/replace invariant requires one stable snapshot;
- process consumers get exact closures such as `sessionManager: { root.userScope.sessionManager }`;
- a root-owned factory that genuinely needs broad composition access may use one composition-private current-scope reference exposing only `UserScope`.

### Escaping current-scope closures

Removing a local scope alias requires a second pass over closure semantics. If an initializer stores the closure, the argument is `@escaping`: Swift requires explicit `self`, while capturing a local `userScope` snapshot would compile but keep routing to the pre-logout scope.

For a capability stored beneath the process root, use an explicit capture that follows replacement without retaining the root:

```swift
ConnectionRepository(
    commanding: { [unowned self] in self.userScope.connectionOrchestrator },
    stateRepository: { [unowned self] in self.userScope.vpnStateRepository }
)
```

Use `unowned` only after proving the process root outlives the stored capability. Otherwise use `weak` and define the missing-root behavior explicitly. Trace the full ownership chain before choosing the capture; in the iOS environment path, a plain strong `self` creates `IOSCompositionRoot → HostingControllerFactory → environment capabilities → closure → IOSCompositionRoot`.

Before push, inspect every closure changed by alias/provider removal, read the receiving initializer to determine whether it is escaping, and build iOS and tvOS locally; the compiler catches missing explicit `self`, but not a stale-scope snapshot capture.

The broad scope reference must remain under `Windscribe/App/Composition/` and must never reach features, managers, repositories, delegates, or view models as a generic resolver.

## Cycle policy

Flattening must reveal service cycles, not turn them into graph cycles.

1. Confirm the concrete services really depend on one another.
2. Narrow or remove a responsibility edge when possible.
3. If the relationship is genuinely late-bound, retain one narrowly named typed provider or callback.
4. Put each retained provider in its own file under `Windscribe/App/Composition/Providers`, add the matching Xcode group/source memberships, and document the exact cycle or process↔user lifetime transition plus why synchronization/weak ownership is required.
5. Name every lookup for the concrete result (`resolveSessionManager()`, `resolveVPNManager()`, `resolveReceiptVerificationService()`); a generic `resolve()` hides meaning at the call site.
6. Keep the provider internal to composition and fail clearly outside the current scope.
7. Never add graph-to-graph weak links for one service relationship.

Known relationships that may require narrow seams during the first simplification:

- Wi-Fi needs the eventual VPN manager while VPN construction needs Wi-Fi state;
- VPN needs the current session manager while session cleanup needs VPN services;
- session badge reset calls push notifications while push notifications depend on session;
- the process StoreKit listener must route verification to the current user-scope receipt service.

Migration-era leaf/connection, connection-data/connection, and support-graph bindings are grouping artifacts and should disappear.

## Implementation approach

Keep the change behavior-preserving and split it into reviewable slices:

1. Introduce one direct `UserScope`; move service identities and teardown into it while preserving lazy initialization and exact identities.
2. Remove same-lifetime graph wrappers, optional subgraph navigation, and graph-level bind/set calls.
3. Move app/window ownership directly under `IOSCompositionRoot`; remove `IOSApplicationGraph` if it has no distinct lifetime.
4. Remove delegate dependency bundles and the service-mirroring current-scope provider.
5. Update UIKit factories and SwiftUI capability creation to read direct scope identities without exposing the scope to consumers.
6. Update repository architecture docs only after the final source shape is known.

Temporary root-facing compatibility properties are acceptable only between bounded slices, with an explicit owner for deletion in the next slice. Do not expose them to feature code.

## Structural checks before building

- `git diff --check` against the verified target;
- search source and project files for retired graph/application/dependency-bundle/provider names;
- run `scripts/pbx_audit.py` (from the repo root) to confirm deleted references are gone and shared `UserScope`/provider files sit in both iOS and tvOS `PBXSourcesBuildPhase` lists;
- build `Windscribe-Debug` and `WindscribeTV-Debug` locally and run `fastlane test`, then confirm exact-head `LintCheck`, `UnitTest`, `Build-iOS`, and `Build-tvOS`.

## Verification

Require all of the following at the final implementation head:

- one process `CoreGraph` and one replaceable `UserScope` in the iOS app;
- no same-lifetime `UserScope*Graph` hierarchy, graph-level bind/back-reference, delegate dependencies bundles, or service-mirroring provider;
- every retained provider has one documented file under the composition `Providers` group and belongs to every target that compiles its consumer;
- process identities stable across logout/relogin;
- every user identity stable before logout and replaced after logout;
- old user services/subscriptions released after teardown;
- process handlers read replacement services;
- the StoreKit listener remains a stable `CoreGraph` identity and routes to the replacement receipt verifier;
- authenticated UI detaches before old-scope teardown;
- no generic resolver/container/global service singleton;
- exact-head lint, unit, iOS, and tvOS MR jobs;
- cold launch, login, logout, second login, push/deep-link/shortcut/lifecycle, StoreKit, and physical VPN protocol smoke checks.
