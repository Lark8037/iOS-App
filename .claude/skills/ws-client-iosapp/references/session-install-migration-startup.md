# Fresh-install, Keychain migration, and startup-root coherence

Use this when a reinstall/fresh-install bug briefly exposes authenticated UI, privacy notices, or other main-screen state before the welcome flow.

## Durable debugging pattern

A reinstall can reset app-group `UserDefaults` while leaving Keychain items intact. Treat “fresh install” as a cross-store transition, not simply “all state is empty.” Trace these in initialization order:

1. App/scene delegate startup and migration order.
2. Composition order for migration, session repository, database, and session store.
3. Keychain-backed auth/session reads performed during repository initialization.
4. In-memory auth caches populated before migrations run.
5. Startup root selection (`welcome` versus `main`).
6. Main-controller `viewDidLoad` presentations.
7. Session synchronization/logout that can replace the root moments later.

A storage migration that deletes stale Keychain auth directly can still leave a previously constructed repository cache populated. Clear session auth through the repository’s authoritative mutation API when that API updates both persistence and memory. Otherwise startup can select authenticated UI from stale memory even though Keychain is already clean.

## iOS app paths to inspect

Verify current source before relying on these names:

- `AppDelegate.swift` — migration and first-install marker order.
- `Repository/Migration/MigrationRepository.swift` — fresh-install auth cleanup.
- `Repository/User/UserSessionRepository.swift` — auth cache initialization and mutation.
- `Data/Database/RealmKeychainPortMigration.swift` and `Data/KeyChainDatabase/SessionKeychainStore.swift` — stale persisted-session cleanup.
- `Managers/Window/WindowSetupService.swift` — startup-root choice.
- `Managers/Session/SessionManager.swift` — failed sync and logout/root replacement.
- `ViewControllers/MainViewController/MainViewController+LifeCycle.swift` (exists only on `main`; neo-5.0's iOS Home is `Features/Home/iOS`) — synchronous startup presentations.

## Regression-proof verification

Do not stop at asserting that a storage deletion method was called. Model a stale Keychain value that is cached before migration, then verify observable post-migration state:

- persistent auth is absent;
- the live repository’s `sessionAuth` is `nil`;
- startup chooses the unauthenticated root;
- authenticated-only popups are not presented;
- valid existing-user migration still preserves the session.

Unit tests prove the cache/migration invariant; the visual root transition needs a simulator reinstall run (delete app, keep Keychain) and, if required, a device run after asking the device's owner. Code tracing alone is not a reproduction. Manual QA covers reinstall-after-login, true first install, and update of an authenticated install.
