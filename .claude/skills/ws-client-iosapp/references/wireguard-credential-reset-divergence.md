# WireGuard credential-reset divergence triage

Use when WireGuard stops connecting after the account’s VPN credentials are reset, especially when iOS reports **Authentication failure** after apparently successful session/config refreshes.

## Evidence interpretation

- Prove scope across named normal locations/nodes, WireGuard ports, and at least two network paths. Once the same immediate failure spans nodes plus cellular and Wi-Fi, stop repeating location/port churn and inspect credential lifecycle.
- Treat post-failure `No route to host`, offline, or API-refresh errors as potentially secondary. Establish ordering: tunnel attempt → disconnect classification → refresh failure.
- The app’s **Authentication failure** is a local classification, not proof that a backend explicitly rejected credentials. At the audited 3.13.1 source, `ConfigurationsManager+Connect` mapped NetworkExtension disconnect codes `8`, `12`, and `50` to `VPNConfigurationErrors.authFailure`. Capture the exact domain/code before assigning server-side blame.
- Garry/debug-log summaries are not raw logs. Use them for narrowing only; obtain the authorized raw report when exact WireGuard-init, key, or NetworkExtension events matter.

## Lifecycle trace

Trace these boundaries in the exact shipped build:

1. Website/backend reset deletes registered WireGuard public-key metadata/interface allocations.
2. Local `WgCredentials` may still hold a Keychain private key plus persisted preshared key, addresses, allowed IPs, and server fields.
3. `WireguardConfigRepository.wgInit()` decides whether to call `wgConfigInit`; verify the actual call/result rather than inferring from generic “server config and credentials updated” logging. Its `hasConnectedOnceEndpoints` set is process-local: after a cold host-app restart, the next app-initiated WireGuard connection treats the endpoint as first for the new repository instance and calls `wgConfigInit` even when persisted credentials are initialized. This normally re-registers the persisted public key; it does not necessarily generate a new key. Background/foreground within the same process and NetworkExtension-only/on-demand startup are not equivalent.
4. `WireGuardTunnel/PacketTunnelProvider` reloads local credentials and constructs the tunnel config.
5. `fetchLastDisconnectError()` is translated to the app-visible error.
6. The auth-failure retry path refreshes the session and protocol credentials, then reconnects.

At the audited 3.13.1 source, the retry path refreshed Session, OpenVPN credentials, IKEv2 credentials, and location validity, but did not explicitly invalidate/re-register WireGuard material. That can preserve client/server divergence after a server-side credential purge.

## Login-path trap

Do not equate “logged in successfully” with “WireGuard state was cleared.” Trace the exact authentication mode, not only whether the screen is legacy or Neo:

- `SessionManager.login(auth:)` called `wgCredentials.delete()` before completing login, but the audited callers were XPress/login-code paths.
- Standard username/password login paths can obtain a `SessionModel` directly, then call `updateFrom(session:)` and `updateAfterLoginIn()` without passing through `SessionManager.login(auth:)`. This includes Neo `LegacyLoginAuthenticator.completeLogin(session:)` and can also include the legacy credentials screen.
- Signup completion can use the same `updateFrom` + `updateAfterLoginIn` sequence without WireGuard cleanup.
- A full Preferences/Account logout routed through `SessionManager.logoutUser()` and cleared WireGuard state.

Post-auth parity now goes through `SessionManager.completeAuthentication(session:mode:)` on `main` (#1151). Every sign-in path must route through it: Neo `completeLogin`/`completeSignup`, legacy iOS `LoginViewModel`/`SignUpViewModel`, tvOS login/signup/ghost creation, `login(auth:)` (login code), and Apple sign-in, which bypasses `SessionManager` (`SSOManager` writes `userSessionRepository.update` directly; clear only for `getSession()`, not `reauthenticate()`). Ghost-account claim keeps the key (same account; owner decision).

Therefore distinguish:

- XPress/login-code login through `SessionManager.login(auth:)`;
- standard username/password or signup completion through direct session updates;
- an explicit full logout followed by login.

If a verified full logout occurred, do not stop at the bypass hypothesis. Check whether local deletion succeeded and whether the next connection performed a successful fresh `wgConfigInit`.

## Minimum decisive evidence

Collect, without exposing keys:

- exact app build/SHA or pipeline mapping, not marketing version alone;
- whether local WireGuard cleanup ran and succeeded;
- whether a fresh public key was generated;
- whether `wgConfigInit` ran, its safe status, and whether backend registration exists;
- the exact `NEVPNErrorDomain`/provider error code and ordered timestamps;
- whether the tunnel used the newly initialized material;
- one physical-device reproduction after cleanup/re-registration.

Useful verdicts:

- **Stale local material:** backend reset succeeded; client reused old key/config and skipped or failed re-init.
- **Registration failure:** client generated/attempted fresh material but backend did not persist or accept it.
- **Misclassification:** exact NetworkExtension/provider failure was mapped to auth without credential evidence.
- **Secondary routing loss:** API reachability fails only after the tunnel attempt and should not be promoted to root cause.

## Logging and error differentiation

A logging-only MR can land before recovery behavior is settled. At the audited source:

- `FileLogger` emitted JSON lines with only `tm`, `lvl`, `mod`, and `msg`; there was no connection-attempt or process/source field.
- The host app and Network Extensions instantiated separate loggers against the same app-group `windscribe.log`. Keep cross-process lifecycle markers small and flush extension failure markers immediately; if evidence still disappears, investigate cross-process read/merge/rewrite loss separately rather than inflating this defect MR into a logger redesign.
- `lookForAuthFailure()` mapped disconnect codes without recording the original domain/code. `getConnectError()` logged the full `NSError`, then classified by code alone. Prefer privacy-safe structured fields—protocol, known source, domain, numeric code, and typed provider reason—over dumping `NSError.userInfo`.
- WireGuard already had typed `PacketTunnelProviderError` cases and an `ErrorNotifier` file keyed by `activationAttemptId`, but the app connection path did not consume those reasons before collapsing failures to `authFailure`.
- Provider error code `50` represented more than one condition, including missing local WireGuard initialization and control-plane/session conditions. Numeric code alone is therefore not a user-facing reason.
- Device/app/build metadata was logged at process startup, but `getLogData()` exported only the newest bounded log window and debug-log submission sent that text unchanged. Add current app version, build/pipeline ID, OS version, and a log-schema version at export/submission time so startup metadata cannot age out. Keep timestamped JSONL chronological by appending this export-time metadata after the event records unless the format has a separate metadata envelope.

Use one short random attempt ID across host-app configuration, `wgConfigInit`, tunnel startup, provider failure, disconnect classification, recovery, and final outcome. Pass it into provider startup using the existing `activationAttemptId` option path where applicable. Recommended ordered markers:

1. `attempt.start`
2. `wg_init.decision` — not initialized, first endpoint, IPv6 refresh, forced recovery, or skipped
3. `wg_init.result` — success or safe API/transport category
4. `config.persisted` — generation counter only
5. `tunnel.start`
6. `provider.failure` — typed provider reason or safe domain/code
7. `disconnect.classified`
8. `recovery.result`
9. `attempt.end`

Safe fields include source (`app`/`wg-extension`), trigger (`manual`/`on-demand`/`recovery`), protocol, stage, retry count, API error code, domain/code, whether persisted or refreshed material was used, and a local generation counter. Never log keys, key fingerprints, session hashes, preshared keys, generated configs, addresses, or raw API responses.

Keep the internal taxonomy more specific than the UI copy. Useful reasons include explicit account/session invalidation, WireGuard registration failure, missing/incomplete WireGuard configuration, typed provider configuration/DNS/backend failures, network unavailable, timeout, and unknown system failure. Codes `8`, `12`, or `50` without protocol/domain/source evidence must not become “sign in again.” Map typed internal reasons to concise user actions, and on Neo use the existing inline error state without also firing the legacy modal.

## Work decomposition and sequencing

Keep this class of fix in three independently closable portions; logging belongs with the behavior it explains rather than as a fourth orphan workstream:

1. **WireGuard registration correctness and lifecycle logging** — success-only endpoint bookkeeping, bounded force-refresh capability, one attempt ID through host/init/config/extension, ordered safe markers, and export-time build metadata.
2. **Typed failure classification and UX** — preserve protocol/domain/code/provider reason, consume typed provider errors, trigger recovery only for eligible reasons, and map the final reason to legacy/Neo feedback without duplicate surfaces.
3. **Post-auth lifecycle parity** — one narrow session-layer cleanup operation used by every login/signup/session mode, with safe cleanup outcome logging and behavior tests.

After agreeing the attempt-ID and typed-reason contracts, the three implementation lanes can start in parallel. Final automatic-recovery wiring depends on both the force-refresh seam and typed classification; final user copy depends on the typed reasons; physical-device QA waits for the integrated exact head. Coordinate overlapping files: registration/logging and classification can both touch `WireguardConfigRepository` and `ConfigurationsManager+Connect`, while post-auth parity is mostly isolated to session/authentication adapters.

If the requester asks for GitLab tracking, prefer real child `Task` work items under the parent issue with closure-complete `Overview`/`Action Items` descriptions. Do not copy parent labels, assignees, or status unless requested.

## Support and Garry recovery guidance

For an active account where WireGuard authentication/credential failure begins after VPN credentials or WireGuard keys were reset, use one bounded two-step recovery sequence:

1. Have the user **fully close and reopen the host app**, then retry the same WireGuard connection once. On iOS, the next app-initiated connection after a cold process restart recreates the repository's process-local endpoint state and calls `wgConfigInit` again with the persisted public key. This is re-registration, not proof that a new key was generated. Merely backgrounding/foregrounding the app is not enough.
2. If that still fails, have the user perform one **full in-app logout through Preferences/Account**, log back in, and retry WireGuard once. The audited full-logout path clears local WireGuard state so the next initialization can create/register fresh material.

Keep the instruction precise and bounded:

- do not equate website/chat login, session refresh, ordinary reauthentication, or a NetworkExtension-only/on-demand start with either recovery step;
- retry the same named location/protocol/port so only credential lifecycle changes;
- warn that server-side credential reset invalidates manual WireGuard/OpenVPN configs, which must be regenerated;
- do not apply this to every generic `Authentication failure`, because the app label can be a NetworkExtension error classification rather than credential proof;
- if either step was already completed after the reset, do not repeat it;
- if the failure remains after the sequence, capture one fresh post-login debug log with the decisive markers and proceed to engineering/escalation.

A support prompt that says apps always auto-regenerate keys on the next connection is too strong. Prefer the exact distinction: a cold iOS host-app restart lets the next app-initiated connection re-register persisted material; full logout/login is the one-time fallback that clears local material.

## Attributing later TestFlight connection failures

When a later build reports WireGuard plus IKEv2 failures and someone asks whether a registration/logging MR caused them:

1. Map the app build number to its exact SHA (see `testing-ci-release.md`, "Mapping a build number to a commit") and verify the candidate MR's squash/merge commit with `git merge-base --is-ancestor`. Log markers are supporting evidence, not a substitute for commit ancestry.
2. Compare the candidate MR's exact parent→squash diff with the failing build. Separate logging-only changes, WireGuard-only startup/registration changes, and shared post-connect behavior.
3. Order the raw events. A credential/init defect normally fails before the tunnel is usable or produces an explicit init/provider failure. If both WireGuard and IKEv2 reach NetworkExtension `Connected` and only then fail token, DNS, routing, or check-IP validation, investigate shared post-connect readiness instead.
4. Use the unaffected protocol as a control. A WireGuard-specific change such as passing `activationAttemptId` through `NETunnelProviderSession.startTunnel(options:)` is a weak shared-cause candidate when IKEv2 uses the unchanged start path and exhibits the same downstream failure.
5. Verify that the candidate MR did not touch scene/network-transition handling, `pinIPAndTestConnectivity`, bridge readiness, DNS, or IKEv2 startup before attributing a foreground/Wi-Fi-transition regression to it. A new attempt ID or lifecycle marker may reveal the race without causing it.
6. Keep UI layout symptoms separate unless the same reproduction/log sequence proves coupling. Different-account logs and no changed scene/layout files mean “possibly adjacent,” not one root cause.

For the shared post-connect class, inspect how quickly validation begins after `.connected`, retry count/delay, bridge host clearing/repopulation, `setConnectedState`, DNS/token ordering, and whether a previous profile is simultaneously transitioning. A fast `No route to host` followed by IKEv2 DNS success but HTTP timeout is stronger evidence of route/bridge readiness than of WireGuard registration divergence.

## Implementation-audit pitfalls for registration and correlation work

When auditing or implementing the registration/logging child independently from typed failure classification:

- Keep automatic recovery eligibility out of the registration seam. Expose a bounded force-existing-key capability, but do not trigger it from numeric `authFailure` mappings; typed reason selection and the final reconnect loop belong with failure classification.
- `WgCredentials.getPublicKey()` is not a strict “existing key” read: it calls `getPrivateKey()`, which generates and stores a private key when lookup fails. A force-existing-key path needs a non-generating accessor or `createIfMissing: false`; if the key cannot be read, preserve the failure rather than silently rotating. Apply the same rule after registration: local-IP derivation and `asWgCredentialsString()` must also require the already-registered private key. If either path generates a replacement after `wgConfigInit`, the saved tunnel can contain a key that the server never registered.
- Move endpoint insertion behind `saveInitResponse` in every successful branch, including key-limit retry branches. A declined prompt or thrown API call must leave the endpoint uncached. Registration success remains valid even if later IP generation or template-file writing fails. Errors thrown inside a `catch` body are not handled by sibling catches on the original `do`; wrap the key-limit subflow in an inner `do/catch` so decline and retry failure still emit the terminal `wg_init.result` marker.
- Do not add synchronization for hypothetical overlap. First enumerate production call sites and trace retry/cancellation sequencing. If the live flow has one caller and sequential retries, keep the credential path direct; endpoint success bookkeeping and once-per-attempt refresh bounds do not themselves require an actor or waiter queue. Only when runtime evidence or an explicit requirement proves overlapping credential writes should you add single-flight coordination around the full init → local-IP generation → template persistence sequence and a matching concurrent regression test.
- Generate one random attempt ID at the outer connection attempt and reuse it across existing retries. The host must start WireGuard through `NETunnelProviderSession` options; merely reading `activationAttemptId` in `WireGuardTunnel/PacketTunnelProvider.startTunnel(options:)` leaves correlation dead if the host still calls parameterless `startVPNTunnel()`. Validate/canonicalize the option in the extension before logging it; nil/invalid means OS or on-demand startup. A default `UUID()` property on `VPNUserSettings` is insufficient when retry branches call `makeUserSettings()` again: that silently creates a new ID for the retry. Create the ID in the outer retry owner (or an explicit attempt context) and pass it through every build/reconnect call in that logical attempt.
- Audit every completion path for a terminal marker. Timeout cleanup commonly completes from a nested `Task` and can bypass the outer connection `catch`; key-limit decline/retry failures can escape from inside a `catch` body. Add focused coverage or a deterministic source invariant for `attempt.end`/`wg_init.result` on success, cancellation, timeout, prompt decline, and retry failure.
- Actor-isolated calls cannot be placed directly inside the short-circuit condition of `&&` or `||`: Swift implements the RHS as a synchronous autoclosure, so `if requested && await actor.consume()` fails with both “actor-isolated call in a synchronous nonisolated context” and “await in an autoclosure.” Await into a local value first, then branch. Because `WireguardConfigRepository.swift` belongs to the app, tvOS, and WireGuard extension targets, one such compile error can fail `UnitTest`, `Build-iOS`, and `Build-tvOS` simultaneously; fix the shared source once, build the iOS and tvOS schemes locally in Xcode, and (once the requester asks for the push) verify the new exact-head MR pipeline rather than retrying stale jobs.
- Put export metadata in `FileLoggerImpl.getLogData()` so all legacy, Neo, popup, view-log, and tvOS submission paths inherit it. Startup `logDeviceInfo()` is debug-only and can age out. Keep metadata JSONL-compatible, reserve its bytes inside the bounded export window, and append it after timestamped event records to preserve chronological ordering.
- Keep new lifecycle markers free of `VPNConfiguration.description`, endpoint/hostname/address data, raw API payloads, key material/fingerprints, and uncontrolled `NSError.userInfo`. Extension failure markers should flush immediately, while recognizing that process-local logger queues can still lose lines during cross-process read/merge/rewrite races; do not inflate the behavior MR into a logger redesign without evidence.

Target-membership checks at the audited multi-target layout:

- `WireguardConfigRepository.swift`, `WgCredentials.swift`, and `WireguardAPIManager.swift`: Windscribe, WindscribeTV, and WireGuardTunnel.
- `ConfigurationsManager+Connect.swift` and `ConfigurationsManager+config.swift`: Windscribe and WindscribeTV.
- `FileLogger.swift` and `FileLoggerImpl.swift`: Windscribe, WindscribeTV, PacketTunnel, SiriIntents, WireGuardTunnel, and HomeWidgetExtension.
- Protocol changes must update test-only conformers such as `ConfigurationsManagerAccessWireguardConfigRepository`. The active `MockWgCredentials.swift` is under `WindscribeTests/Mocks/Models/`; a same-named file under `Mocks/Services/` may be orphaned, so verify project membership rather than editing by basename.

## Review/fix direction

- Treat endpoint/init bookkeeping as a success cache, not an attempt cache. In the audited implementation, `hasConnectedOnceEndpoints.insert(currentEndpoint)` ran before `wgConfigInit`; a failed init could therefore suppress another init for that endpoint within the same repository instance while stale persisted material remained. Mark the endpoint only after a successful init response is saved, and test failure followed by retry.
- Preserve successful-login side effects consistently across every auth mode using the narrowest existing session/credential capability. Avoid duplicating WireGuard cleanup ad hoc in view models.
- Do not mark a node failed merely because a credential-scoped or WireGuard-registration failure occurred; reserve node exclusion for node-specific timeout/connectivity failures.
- Keep recovery bounded: re-register the existing public key once, rotate the local key only for a verified key-rejection condition, rebuild from returned material, and preserve the exact terminal error.
- Keep user-facing classification separate from account sign-in. A tunnel/config failure should not say “sign-in failed” without account-auth evidence; current and Neo surfaces should consume the same typed reason, with no duplicate inline error plus modal.
- Test the observable sequence—reset or stale registration → login/recovery → fresh WireGuard registration → tunnel built from returned material → successful physical-device connection—not only helper calls.

## Pre-ready invariant review

Before marking a WireGuard registration/credential MR ready, review the final diff for these invariants:

- key generation happens only before registration, never during force-refresh IP/config generation;
- one attempt ID survives built-in retries;
- every terminal path logs its result;
- the endpoint success cache updates only after successful persistence.

Do not require single-flight coordination unless the live call graph or runtime evidence proves overlapping credential writes. Minimum focused tests: failed init → same-endpoint retry, forced refresh with missing key material, returned-material use, retry cap, and key-limit decline/retry failure; add a concurrency test only when implementing a demonstrated concurrency requirement. If a later review finds a high-severity gap after handoff, tell the reviewer; return the MR to Draft and push the fix only when asked, and mark it ready again only after a fresh exact-head pipeline passes.
