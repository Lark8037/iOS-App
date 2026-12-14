# VPN and NetworkExtension policy

Trace user settings through `VPNUserSettings`, configuration mutation, On-Demand rules, `includeAllNetworks`/`excludeLocalNetworks`, provider startup, tunnel validation, and disconnect cleanup. Logged `KillSwitch` can reflect applied NetworkExtension policy rather than the visible toggle. At audited `main`, the earlier deferred-strict-policy fix had been reverted: startup again enables On-Demand and can force `includeAllNetworks = true`. Treat the archived defer-until-validation fix as a design/triage record, not shipped behavior, until live ancestry proves otherwise.

Do not apply strict always-on/`requiresVPN` policy before successful validation if it can wedge ordinary traffic. Manual disconnect behavior and On-Demand re-enable are separate. PacketTunnel/DNS stalls over utun with active compulsory profiles indicate provider/dataplane/DNS forwarding before account or allowlist problems. Simulators cannot prove tunnel behavior; use real-device `nesessionmanager`, CFNetwork, provider, and route/DNS evidence.

## Custom resolver input contract

Reverify `Windscribe/Managers/VPN/DNS/DNSSettingsManager.swift`, `DNSValue.swift`, `RegexConstants.swift`, settings call sites, and both PacketTunnel providers before current claims. At the audited default-branch head:

- plain DNS accepts IPv4 and IPv6 literals and maps them to `NEDNSSettings`;
- DoH uses a URL and maps to `NEDNSOverHTTPSSettings`; user guidance should require `https://` even though the current regex also matches `http://`;
- DoT is entered as a bare hostname and maps to `NEDNSOverTLSSettings.serverName`; do not advertise `tls://` or `dot://`;
- DoH3 and DNS stamps have no `DNSValueType` and are unsupported by this path;
- hostname-based DoH/DoT values are resolved with `AF_INET`, and settings call sites require a non-empty server list before persistence, so an IPv6-only resolver hostname fails even though a literal IPv6 DNS address succeeds;
- there is no desktop-style second-upstream/split-DNS or Control D API-key/device mode; tvOS explicitly hides Custom DNS for a selected IKEv2 path.

Treat regex acceptance, asynchronous bootstrap resolution, persistence, NetworkExtension construction, and real tunnel DNS behavior as separate proof layers. The DoT regex has narrow TLD assumptions and is not itself a complete DNS-name specification.

## Cellular services, IMS, and RCS

Apple's live DocC for [`NEVPNProtocol.excludeCellularServices`](https://developer.apple.com/documentation/networkextension/nevpnprotocol/excludecellularservices) reported on 2026-08-16 that the property was introduced in iOS 16.4, defaults to `true`, and only applies when `includeAllNetworks` is also `true`. Apple names Wi-Fi Calling, MMS, SMS, and Visual Voicemail as examples; cellular-only services such as VoLTE are excluded automatically. Apple does not explicitly name RCS or IMS in this contract, so do not infer that RCS is covered merely because the documented examples work.

At the audited 3.13.1 release branch and current `main`, Windscribe set `includeAllNetworks`/`excludeLocalNetworks` but did not explicitly assign `excludeCellularServices`. Source absence is therefore not proof that cellular services are captured: verify the saved profile's live property value on the affected physical device before proposing an explicit assignment. If readback is already `true`, setting it explicitly is a no-op, not a fix.

Windscribe app/debug logs can prove tunnel state, endpoint, DNS configuration, and general connectivity, but they may contain no RCS/IMS event because the OS/carrier stack owns that traffic. A healthy WireGuard validation does not clear a selective RCS path failure. For RCS triage:

1. correct exact OS/build metadata before source attribution;
2. separate Wi-Fi from cellular and, on dual-SIM devices, test each active data line explicitly;
3. hold server/protocol constant while comparing default Windscribe DNS with custom DoH, then vary one tunnel policy at a time;
4. test new outbound, inbound, and attachment traffic with exact timestamps;
5. read back `includeAllNetworks` and `excludeCellularServices` from the saved profile;
6. use privacy-reviewed iOS system/carrier diagnostics when the app log contains no RCS event.

### Historical analogues are evidence, not inherited conclusions

Two older `ws/client/iosapp` issues can look like an RCS recurrence:

- `#303` reported MMS breaking while the VPN was active on iOS 16.1. It was closed without a linked MR or resolution note, so GitLab does not prove why it was closed or preserve a defensible “nothing we can do” conclusion. It also predates the iOS 16.4 availability of `excludeCellularServices`.
- `#298` covered Apple Watch/Wi-Fi Calling with Kill Switch and led to MR `!61`, which introduced Allow LAN/`excludeLocalNetworks`; that is not a cellular-services or RCS fix.

When a human remembers an old symptom, hydrate the issue, state events, linked/closing MRs and actual diff before carrying its diagnosis forward. Similar user-visible failures across MMS, Wi-Fi Calling and RCS do not establish one routing cause.

### Affected-device profile and routing proof

The iOS Settings UI does not expose the saved `NEVPNProtocol` policy booleans. On an internally controlled device, inspect them through LLDB after `loadFromPreferences()`. For a remote affected customer, the practical path is a narrowly instrumented diagnostic/TestFlight build.

Use the existing manager lifecycle in `ConfigurationsManager.swift`: read the active manager only after `loadFromPreferences()`, and record the same readback after save/reload, once connected, and after Wi-Fi/cellular transitions. Log only:

- manager/protocol class;
- `includeAllNetworks`;
- `excludeCellularServices` (iOS 16.4+);
- `excludeLocalNetworks`;
- `excludeAPNs`;
- `isOnDemandEnabled`.

Do not log VPN endpoints, DNS URLs, destination IPs, keys, carrier/account identifiers or customer traffic. `ConfigurationsManager+Info.swift` is the natural bounded home for this diagnostic because `ConfigurationsManager.logger` and `getManagerName(from:)` are already available. Preserve the distinction between the user-facing Kill Switch setting and the saved profile's applied `includeAllNetworks` value.

For a non-shippable diagnostic branch, use this minimal implementation shape:

- guard the helper and its call site with `#if os(iOS) && INTERNAL`, plus `#available(iOS 16.4, *)` for `excludeCellularServices`;
- log through `logI(..., flushImmediately: true)`: `logD` is absent from release-optimized internal/TestFlight builds;
- call the helper after `reloadManagers()` has obtained the saved managers. The existing save→reload trigger then covers startup and later profile changes without new UI, permissions, endpoints, models or packet hooks;
- prefer the compile-time `INTERNAL` guard for intentionally non-shippable diagnostics instead of leaving the implementation in the production binary behind a runtime-false branch.

The existing local log is retained under the app's normal bounded policy and leaves the device only through the user's explicit **Send Debug Log** action, which is account-associated. Configuration booleans, protocol enum, VPN status and ordinary timestamps are acceptable. Do not add SSID, serialized On-Demand rules, carrier/SIM details, phone/subscriber identifiers, server/DNS/provider configuration, destination metadata, packet contents, RCS recipients, silent upload or backend telemetry.

Interpretation:

- saved `excludeCellularServices == false` under `includeAllNetworks == true` is a concrete profile-policy finding;
- saved `excludeCellularServices == true` makes an explicit assignment a no-op, not a fix;
- either value still does not prove whether iOS classifies RCS/IMS as a cellular service.

For routing evidence, keep server/protocol fixed and run Always On off/on across cellular-only, Wi-Fi-only, each active data line, default Windscribe DNS, and custom DNS. Record exact timestamps for outbound, inbound and attachment tests. Pair the safe profile readback with a timestamped macOS Console capture and an iOS sysdiagnose. The app log cannot label carrier-owned RCS traffic.

Use RVI/`tcpdump` only on a company-owned test device with a controlled account and preferably the same carrier/SIM shape. Compare bounded captures around the exact test window for direct-versus-tunnel path changes, but do not claim that an unlabeled flow is RCS merely from its endpoint. Raw pcaps and sysdiagnoses are sensitive: never request customer packet capture by default, require explicit consent and secure transfer for customer diagnostics, minimize retained evidence, and do not attach raw captures to ordinary GitLab discussions.

For a diagnostic branch explicitly not intended to merge, make the issue handoff self-contained (push the branch and post the issue note only when the requester asks): mark the branch **do not merge**, state that an `INTERNAL` build is required, link the exact full commit SHA, and include the physical-device matrix plus the interpretation gate above. Read the full SHA with `git rev-parse HEAD` after the final commit and verify the stored issue note against the live branch; never construct a full SHA from its short prefix. With no MR, the repository's MR-only lint/test/build jobs will be skipped, so say that plainly and treat the internal physical-device build as the outstanding verification.

Do not promise that a server, protocol, DNS change, Allow LAN, or explicit `excludeCellularServices = true` assignment is a workaround until the physical-device matrix demonstrates it.

## First-profile approval lifecycle races

Treat a fresh-install failure immediately after `saveToPreferences()` as a host-app lifecycle race until logs disprove it. The iOS VPN approval/passcode UI resigns and reactivates the app while the save/start operation is still in flight; iPad and iPhone can produce different callback timing without implying a device-family tunnel incompatibility.

Trace one ordered timeline across these events:

1. configuration build and `saveToPreferences()`;
2. `sceneWillResignActive` / `sceneDidBecomeActive` around system approval;
3. `startVPNTunnel()`;
4. foreground policy/cleanup handlers;
5. `NEVPNStatus` transitions;
6. any subsequent save/reload and `NEVPNError.configurationStale`.

A proven failure pattern at the audited 3.14.0 path was: foreground handling ran just after `startVPNTunnel()`, read cached `vpnInfo` synchronously as `.disconnected`, interpreted `VPNConnectionInfo.killSwitch` as true, and called `simpleDisableConnection()` before the asynchronous status update reported `.connecting`. The tunnel therefore moved `Connecting → Disconnecting → Disconnected`; a later attempt could hit `configurationStale` after competing manager save/reload work. In this pattern, `configurationStale` is a consequence, not the initial root cause.

Important semantic trap: `VPNConnectionInfo.killSwitch` is derived from `protocolConfiguration.includeAllNetworks`, but `VPNUserSettings.applySettings` may force `includeAllNetworks = true` when Allow LAN is off even if the user-facing Kill Switch preference is false. Do not use the logged `KillSwitch: true` value alone as proof that the user enabled Kill Switch. Check the actual preference and why profile policy enabled `includeAllNetworks`.

Review/fix direction:

- do not run disconnected-profile cleanup while `configurationState` is `.configuring` or the live manager is `.connecting`/`.reasserting`;
- avoid making a destructive decision from a cached `CurrentValueSubject` immediately after scheduling an asynchronous state refresh;
- separate user Kill Switch intent from applied NetworkExtension policy;
- on `configurationStale`, reload the manager from preferences before a bounded retry, but fix the competing mutation that made it stale first;
- if the same saved profile later connects from Settings/on-demand, prioritize app orchestration over server, credentials, or tunnel-config theories.

A minimal host-app fix for this race can preserve the existing asynchronous `configureForConnectionState()` refresh, then return before foreground cleanup unless `VPNStateRepository.configurationState == .initial`. Gate every active operation state (`.configuring`, `.disabling`, and `.testing`), not only the cached `NEVPNStatus`: during first-profile approval the cache can still report `.disconnected` after `startVPNTunnel()` while the app-owned connection publisher correctly remains `.configuring`. Keep secondary `connectAsync` timeout/cancellation or `configurationStale` hardening out of this fix unless the stale error persists after the foreground cancellation is removed; it is a separate lifecycle defect with different regression risk.

Verification for this class of fix requires both layers:

- a local Xcode build/test of the affected schemes, then exact-head CI for lint, unit tests, and iOS/tvOS builds;
- fresh-install physical-device QA through `Add VPN Configurations`/passcode return, proving the app reaches Connected, the foreground log records skipped cleanup during the active configuration, and no `simpleDisableConnection()` follows that lifecycle event;
- a normal disconnect/foreground regression check proving disconnected-profile cleanup still runs once configuration state returns to `.initial`;
- iPad plus one iPhone pass because simulators cannot exercise NetworkExtension approval/tunnel behavior.

Map the tested build number to its exact SHA before comparing logs to source (see `testing-ci-release.md`, "Mapping a build number to a commit"). Do not assume current `main` matches the tested binary.

## Manager-load overlap and system-only XPC traps

When a rare crash ends in libxpc/dispatch message release with no app frame, compare exact deployed releases for changes that create, reload, replace or release `NEVPNManager`/`NETunnelProviderManager` objects. A direct NetworkExtension lifecycle delta is a stronger root-cause candidate than unrelated app work visible only on a non-crashing thread, while still remaining a hypothesis until the owning XPC connection is identified.

Prove async overlap from the complete call order, not from method names or queue labels:

1. inspect initialization tasks, `CurrentValueSubject` subscriptions (which emit immediately), app-start work and every foreground callback;
2. enumerate all callers of `loadAllFromPreferences`, `loadFromPreferences`, `fetchLastDisconnectError`, save, remove, stop and manager-cache replacement;
3. state exactly what each lock covers. A lock around error lookup, reload orchestration or final property assignment does not deduplicate two in-flight `loadAllFromPreferences()` requests;
4. compare the previous implementation. A conversion from callback code that held a lock through completion to async code that locks only assignment can unintentionally remove serialization even though the new code appears cleaner;
5. check whether one caller awaits an initial load task while another independently starts a fresh load during the same launch/foreground transition. Main-queue dispatch or actor isolation does not by itself prevent overlap across suspension points.

Do not wholesale revert a freshness reload that fixed a proven stale-manager crash. The narrow candidate is normally to reuse/deduplicate one in-flight manager-load task across initialization, foreground lookup and reload, then preserve fresh-manager semantics for later activations. Keep logout/account-reset save→stop→remove→reload sequences as conditional candidates unless incident context places crashes there.

For source-only evidence, record this as a ranked regression candidate rather than a confirmed fix. A post-release incidence drop after deduplication supports contribution but does not identify libxpc's private invariant.

### `EXC_RESOURCE / PORT_SPACE` during VPN recovery

See `networkextension-port-space-exhaustion.md` (evidence classification, `fetchLastDisconnectError` polling mitigation, manager-load pressure).

## Certificate-revocation checking

Trace certificate-revocation work across protocol ownership, profile creation, provider startup, On-Demand/reconnect behavior, CRL publication, error propagation, retry policy, and UI. A host-side config edit alone is incomplete when a saved NetworkExtension profile may start later without launching the app.

### IKEv2

`NEVPNProtocolIKEv2` has native `enableRevocationCheck` and `strictRevocationCheck` properties. Reverify Apple documentation and deployment availability before implementation. The durable policy distinction is:

- revocation enabled but non-strict: a positive revoked result fails, while inability to contact the revocation service may still pass;
- strict revocation: only a positive “not revoked” result passes.

Set the properties in `IKEv2VPNConfiguration.buildProtocol()` after resolving the required fail-open/fail-closed policy. Native `fetchLastDisconnectError()` exposes certificate-invalid classes but may not identify “revoked” separately from other certificate failures, so do not promise a revoked-specific user message without device evidence.

### OpenVPN

Reverify the exact pinned OpenVPNAdapter revision. At audited revision `6503b7eac2e858b38a13a05ba6daf23dab38a78e`, the Swift package builds OpenVPN3 with mbedTLS and supports inline `crl-verify`; mbedTLS rejects revoked, untrusted, future, and expired CRLs during certificate verification.

Fetch/cache/inject the Windscribe CRL in `PacketTunnelProvider.startTunnel()` before `vpnAdapter.apply()` rather than only in the host-side configuration builder. This covers app-initiated starts, On-Demand starts, reconnects, and Emergency Connect without freezing a soon-expired CRL into a long-lived saved profile. Add an explicit provider-configuration marker for Windscribe-owned OpenVPN profiles; never apply the Windscribe CRL to arbitrary user-imported custom configurations merely because they use the same PacketTunnel target.

CRL freshness is cryptographic state, not HTTP success. Parse and validate the CRL signature, issuer, `thisUpdate`, and `nextUpdate`; an endpoint can return HTTP 200 with an already expired CRL. Conditional fetch metadata such as ETag/Last-Modified can reduce traffic, but it does not replace X.509 validity checks. Before enabling strict behavior, require an operational publication/SLA and an explicit policy for no cache, refresh failure, expired cache, bounded stale grace (if any), and fetch timeout.

Treat CRL/certificate failures as non-retryable across nodes when the failure is CA-wide. Otherwise Auto Mode can churn through every node while no connection can succeed. OpenVPNAdapter currently reports the broad `CERT_VERIFY_FAIL` class; a revoked-specific UI message requires verified structured detail from the adapter/provider. If that detail is unavailable, show an accurate certificate-validation failure rather than parsing unstable localized text or misclassifying it as timeout/authentication.

Verification must cover:

- a valid non-revoked server certificate;
- a deliberately revoked staging certificate;
- endpoint unavailable with empty and populated caches;
- expired, future, wrong-issuer, malformed, and invalidly signed CRLs;
- staging/production endpoint selection;
- app start, On-Demand start, reconnect, and Emergency Connect;
- user custom OpenVPN configs remaining untouched;
- no cross-node retry loop for CA-wide validation failures;
- the exact user-facing error available from real-device NetworkExtension behavior.
