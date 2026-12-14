# False `userStatusChanged` after sleep/wake

Use when WireGuard or OpenVPN records `DisconnectReason.userStatusChanged` even though the account tier did not change.

## Exact-build and evidence intake

1. Map the app build number to its exact source SHA (see `testing-ci-release.md`, "Mapping a build number to a commit"). Do not assume the version bump commit or current `main` is the shipped source.
2. Fetch the attached JSON/NDJSON log through the authenticated project uploads API and keep it private. Extract only the bounded lifecycle timeline needed for analysis.
3. Trace `PacketTunnelProvider.wake()` / `WireGuardTunnel.PacketTunnelProvider.wake()` → `ControlPlane.checkTunnelHealth()` → `stopTunnel(reason:)` → the provider callback → `LifecycleManager.disconnectToUpdateSession()`.
4. Compare the exact shipped SHA with current `main` before claiming the bug is fixed or still present.

## Failure pattern

`ControlPlane` intentionally compares a fresh `/Session` response with the app-group `Preferences.getUserStatus()` value. Preserve that cross-lifecycle design: session/account state does not belong in `OpenVPNConfiguration`, `WireguardVPNConfiguration`, or `NETunnelProviderProtocol.providerConfiguration`.

The historical defect was initialization, not the comparison location:

- `getUserStatus()` returns `false` when the `user-status` key is absent;
- the only writer ran at the end of `SessionManager.checkForSessionChange()`;
- that method requires both old and new sessions;
- `listenForSessionChanges()` applies `.removeDuplicates().dropFirst()`, so it deliberately skips the initial session;
- login or `syncSession()` can establish the first session before Main subscribes, and an identical later refresh can be removed as a duplicate;
- logout did not clear the key, so a different account could inherit the old tier until a later change callback wrote it.

This allows the first active session to leave `user-status` absent or stale. A Network Extension created after that point reads `false` or the previous account's value and can report reason `2` on wake.

Do not infer that missing `SessionManager` debug lines prove the callback did not run: release/internal compilation can omit `FileLogger.logD`. Use source ordering and the available info-level lifecycle evidence.

## Bounded fix shape

- Keep `user-status` in shared Preferences and keep `ControlPlane` reading it on every health check.
- Initialize the preference when `UserSessionRepository.update(session:)` receives the first session (`sessionModel == nil`). Do the synchronous preference write before session-store/location/inventory awaits and before publishing the session.
- Keep the existing `SessionManager.checkForSessionChange()` write for subsequent tier transitions. Do not overwrite the preference on every repository update; the old value remains available while existing session-change handling runs and is replaced at the established end of that flow.
- `syncSession()` already routes an absent in-memory session through `update(session:)`, so the same initialization covers restored sessions and fresh login without another owner.
- Do not add session state to VPN configuration, capture a fixed status in `ControlPlane.init`, remove the shared preference, or default a missing provider field to `false`.

## Verification

Focused repository cases:

1. the first Pro/unlimited session replaces an absent or stale `false` preference;
2. a restored session through `syncSession()` performs the same initialization;
3. a later free/Pro update does not overwrite the old preference inside the repository, preserving the existing `SessionManager` transition owner.

Build and run the affected suites locally in Xcode, then require exact-head `LintCheck`, `UnitTest`, `Build-iOS`, and `Build-tvOS`. Physical-device QA must cover fresh login, restored session, cross-tier account switching, unchanged sleep/wake, and a real upgrade/downgrade while connected. Simulators cannot prove Network Extension sleep/wake behavior. Keep any debug-log export/spinner defect separate unless it reproduces independently.
