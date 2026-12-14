# VPN failure classification, recovery, and UI feedback lifecycle

Use when tracing or changing app-initiated VPN failures across `ConfigurationsManager`, `VPNManager`, WireGuard provider evidence, legacy UIKit/tvOS feedback, and Neo inline error state. Reverify live `main` and `neo-5.0`: the tracks can differ materially, and a default-branch recovery seam may not yet exist on Neo.

## Landing rule

This class is normally a production bug fix and therefore targets `main`. The fact that Neo must eventually consume the same typed reason or render inline feedback does not move the implementation MR to `neo-5.0`. Land the shared classifier/recovery/provider contract and current legacy feedback on `main`; carry it into Neo through the normal forward merge and adapt the Neo-only presentation there. Use a direct Neo target only when the actual changed code is Neo-only/irreversible under ND-001.

Do not import Neo-only `ConnectionStatus`/`ConnectionOrchestrator`/`Features/Home` files into a normal `main` MR just to make every future consumer visible in one diff. On `main`, bind the typed final reason through the live legacy `ConnectionViewModel`/UIKit surface and keep the shared contract forward-mergeable.

## Current trace checklist

1. Start from the real entry point:
   - legacy iOS/tvOS UI → connection orchestrator/view-model → `VPNManager.connectFromViewModel`;
   - Neo `ConnectionActionViewModel` → stateless `ConnectionRepository` → user-scope connection orchestrator → the same `VPNManager` command engine;
   - foreground reconciliation may enter through `LifecycleManager`;
   - on-demand/AppIntents/extension starts can bypass the app-process orchestrator.
2. Trace `VPNManager+Connect.connectWithInitialRetry` into `ConfigurationsManager+Connect.connectAsync` and then configuration construction in `ConfigurationsManager+config`.
3. For WireGuard, continue through `WireguardConfigRepository`, saved credential material, `NETunnelProviderSession.startTunnel(options:)`, `WireGuardTunnel/PacketTunnelProvider`, `ErrorNotifier`, and `fetchLastDisconnectError()`.
4. Trace the terminal value back through retry/recovery, node/protocol failover, session/profile cleanup, legacy feedback, and Neo `ConnectionStatus.error`.
5. Audit all independent feedback producers; a single failure can otherwise generate a Neo inline message, a legacy controller modal, and a separate `VPNManager+ConnectionStatus` alert.

## Evidence must survive classification

Do not convert a disconnect to authentication from a numeric code alone. Preserve a small typed value containing:

- protocol;
- connection stage;
- safe `NSError.domain` and numeric code only;
- attempt-matched `PacketTunnelProviderError`, if any;
- persisted `DisconnectReason`, if any;
- explicit source error such as a WireGuard registration/configuration failure.

Never retain `NSError.userInfo`, raw API responses, endpoint/address data, configs, or key material. Classifier precedence should be explicit account/session evidence, then typed provider evidence, then explicit network/timeout evidence, then domain-qualified system mappings, then unknown system failure. Codes `8`, `12`, and `50` without domain/protocol/source evidence must not produce sign-in copy.

Keep one pure classifier shared by early-failure polling, timeout handling, foreground reconciliation, and tests. Parallel helpers such as `lookForAuthFailure()` and `getConnectError()` must not maintain divergent mappings. Foreground scans should classify the active/current manager rather than accepting a stale error from the first configured profile.

## WireGuard provider-error IPC

`ErrorNotifier` writes two lines to the app-group `last-error.txt`: activation attempt ID and `PacketTunnelProviderError`. The provider clears the file at attempt start and tunnel stop. A durable host reader should:

1. read it before stop/disable cleanup can delete it;
2. require exactly two lines;
3. require the file attempt ID to equal the current logical attempt ID;
4. parse the second line through `PacketTunnelProviderError(rawValue:)`;
5. treat stale/malformed/mismatched data as no provider evidence.

This exact validation pattern existed historically in `TunnelsManager.lastErrorTextFromNetworkExtension`; reuse the mechanism, not its old presentation coupling. Check that every provider failure path notifies: missing/incomplete credentials and adapter `invalidState` have historically bypassed `ErrorNotifier` even when other typed cases used it. OS/on-demand starts have no app attempt ID and require later reconciliation rather than fabricated correlation.

## Recovery policy

Keep automatic recovery in the existing outer retry owner, normally `VPNManager+Connect`, not in a UI view model or numeric-code mapper.

- Recover only a protocol-qualified, explicitly eligible WireGuard registration/configuration reason.
- Re-register the existing public key once with the same logical attempt ID and `forceWireguardRefresh`; do not rotate automatically.
- Rely on `WireguardConfigRepository`'s once-per-attempt guard as a secondary invariant, not the only caller bound.
- Build the retry from returned persisted material.
- Return the recovery attempt's exact terminal typed failure if it still fails.
- Do not exclude a node for account/session, WireGuard registration/configuration, DNS, or backend-start failures. Node exclusion is for node-scoped timeout/connectivity evidence.
- Session/profile reset is eligible only for explicit account/session invalidation, not generic code `50`.

Before claiming recovery exists, search production assignments/callers: a force-refresh field plus repository tests is only an unused seam until a classified failure sets it.

## Failure actions and UI ownership

A typed reason selects an existing product action before it selects copy. On `main`, route terminal typed failures through the live `ConnectionViewModel.handleErrors` contract instead of introducing a parallel subject, alert family, or reason-specific strings:

- `.invalidSession` / `accountSessionInvalid`: log out through `SessionManager`; do not show a sign-in-failed alert. For app-initiated failures, inject `SessionManager` into the live `ConnectionViewModel` and call `logoutUser()` from the `.sessionLogout`/invalid-session branch of `handleErrors`; keep `VPNManager+Connect` focused on propagating the typed failure. Foreground/on-demand reconciliation performs the same action from `LifecycleManager`. If `ConnectionViewModel` gains this dependency, update the iOS and tvOS composition roots/factories that construct it (or both Swinject registrations on `main`) and any direct test constructors. Clear the persisted disconnect reason in non-view-model reconciliation paths before logout so connection-status handling cannot perform the action twice.
- `.accountStatusChanged` and `.userStatusChanged`: these are not invalid-session evidence. Refresh/reconcile the session and reuse existing account-status handling; when the actionable result is an account limitation, use the existing upgrade popup.
- explicit authentication failure: reuse the existing auth/custom-credentials flow.
- network unavailable: reuse the existing no-internet alert.
- WireGuard registration/configuration, DNS, backend startup, timeout, and unknown protocol/system failures: return the unhandled result from `handleErrors` so the established `checkAutoModeFail()` → `ProtocolManager.onProtocolFail()` path tries another protocol and presents the protocol-switch/result UI. Do not add “try again” alerts that compete with automatic failover.

The connection session layer still owns failure state. Neo may later render the shared reason inline after the normal `main → neo-5.0` merge, but the production `main` fix should preserve current actions and avoid inventing future Neo presentation in the same MR. Audit `VPNManager+ConnectionStatus` for a second global alert/reset path and avoid dual presentation while a Neo hosting controller overlays a still-subscribed legacy controller.

Capture Network Extension/provider evidence before calling `stopVPNTunnel`, disabling the profile, or reloading managers: teardown can remove the only typed evidence. When review questions why error lookup occurs before cleanup, make this ordering invariant explicit in the code or MR discussion rather than moving the lookup after teardown.

## Verification and tests

Add pure, parameterized tests before NetworkExtension integration tests:

- classification matrix across protocol/stage/domain/code/provider/disconnect reason, including the same numeric code under different domains;
- provider-error file matching, stale, malformed, and mismatched attempt IDs;
- eligible WireGuard recovery exactly once, same attempt ID, force-refresh set, no key rotation, exact terminal failure preserved;
- no recovery and no node exclusion for ineligible reasons;
- failure-disposition matrix proving invalid-session logout, account limitation → existing upgrade flow, network → existing no-internet flow, and protocol/DNS/backend/timeout/unknown → automatic protocol failover;
- no parallel reason-specific alert/copy path when an established action already owns the failure;
- Neo inline mapping only when working on the later Neo adaptation, with explicit single-surface/no-dual-modal behavior;
- sticky Neo error clears on a new attempt or observed tunnel progress, not on a passive disconnect.

Extend existing `WireguardConfigRepositoryTests` for repository invariants; put classifier/recovery/presentation tests in focused new suites. This repository has manual Xcode target membership, so register every new test/source file in `project.pbxproj` and verify iOS plus tvOS membership where the types are shared.

## Field-log QA boundaries

When judging a submitted log, read its `LogMetadata` footer and map `app_build` to its exact SHA (see `testing-ci-release.md`, "Mapping a build number to a commit") before comparing source. Segmented exports can append extension records after newer app records, so correlate by timestamp and attempt ID rather than file adjacency.

Do not count every `VPNFailure reason=unknown attempt_id=none provider=none system_domain=none system_code=0` as a failed connection. `getGeneralConnectError()` logs its fallback during reconciliation even when no disconnect error exists, then filters out non-account reasons. Require an app-initiated attempt and its terminal outcome. A tunnel reaching `tunnel.connected` and then failing `pinIPAndTestConnectivity` can still return the legacy `.connectivityTestFailed` path without an attempt-correlated typed failure; that proves connectivity retry/result handling, not provider classification or WireGuard registration recovery. Separate these manual regression checks from deterministic classifier/provider-evidence tests and developer-assisted fault injection. Do not ask QA to induce rare backend startup failures by random toggling or to treat an API DNS timeout as proof of a tunnel-provider DNS failure.

## Related references

- `wireguard-credential-reset-divergence.md`
- `vpn-networkextension-policy.md`
- `legacy-neo-rebase-collisions.md`
- `testing-ci-release.md`
