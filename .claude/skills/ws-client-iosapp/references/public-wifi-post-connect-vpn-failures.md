# Public Wi-Fi and post-connect VPN failure triage

Use when iOS/iPadOS reports a tunnel as `Connected` but app validation fails—especially after a Wi-Fi change, on a hotspot, or when WireGuard/IKEv2 fail while an OpenVPN variant works.

## Establish provenance before causality

1. Map the app build number to its exact SHA (see `testing-ci-release.md`, "Mapping a build number to a commit").
2. Prove whether the suspected fix/regression commit is an ancestor of that SHA (`git merge-base --is-ancestor`). Presence in the build is not proof of causality.
3. Diff the suspected commit against its parent and classify changes as registration/configuration, tunnel start, shared post-connect validation, protocol state/failover, NetworkExtension provider behavior, or logging only.
4. If attached logs come from different accounts, exports, or time ranges, do not join their symptoms into one lifecycle. State that the relationship is unproven.

## Read the failure in layers

Keep these states separate:

- **Underlying network available:** session/config/credential HTTPS succeeds before connection and public-IP/latency requests succeed after tunnel teardown.
- **Tunnel configured:** NetworkExtension reports `.connected`; for WireGuard this may mean interface/backend startup, not a completed handshake or usable route.
- **Small-packet data path:** DNS through the tunnel succeeds.
- **Full data path:** TCP connect, TLS handshake, internal token endpoint, and check-IP complete.
- **App validated:** only after the app's own post-connect probe succeeds.

A useful signature matrix:

| Evidence | Likely direction |
|---|---|
| Raw HTTPS fails before VPN | Captive portal or underlying Wi-Fi reachability |
| Raw HTTPS works; WG and IKEv2 fail; TCP OpenVPN works | Hotspot UDP/NAT/filtering is plausible |
| DNS succeeds inside IKEv2 but TLS ClientHello gets no response | UDP encapsulation MTU/fragmentation/return-path blackhole is plausible |
| WG reports connected, then immediate `No route to host` | Host validation may be racing route/handshake readiness |
| Same failure persists for 10–20s after `.connected` | Not explainable by a millisecond-scale readiness delay alone |
| Public-IP fetch succeeds immediately after tunnel disable | Underlying Wi-Fi is usable; focus on tunnel path/policy |

Do not call this a captive portal merely because it is public Wi-Fi. Successful pre-tunnel API calls and immediate post-tunnel public-IP access argue against that. Likewise, do not claim MTU as root cause from one trace; confirm with protocol/transport and reduced-MTU tests.

## Source trace in iosapp

Trace at least:

- `ConfigurationsManager+Connect.swift`: `.connected` polling, `pinIPAndTestConnectivity`, `initBridgeApiIfNeeded`, retry count/delay, profile disable, and disconnection wait.
- `VPNUserSettings.swift`: `includeAllNetworks`, `excludeLocalNetworks`, on-demand, and protocol-specific configuration.
- `ProtocolManager.swift`: network-change refreshes, failed/connected priority, countdown selection, and whether a still-connected NE manager can overwrite a failed protocol state.
- `BridgeApiRepository` / wsnet state: host clearing/restoration, token fetch, DNS cache, and `setIsConnectedToVpnState` ordering.
- WireGuard provider: distinguish adapter/interface ready from handshake/data-plane ready.

Historical precedent matters but mechanism must match. A prior quick-switch race during tunnel teardown is evidence that NetworkExtension status and NWPath can lag each other; it does not prove a post-connect hotspot failure is the same bug. A reverted active-profile rewrite is not a live cause unless source proves it returned.

## Validate success and retry labels against the shipped path

- Check attachment platform/version metadata before combining logs. A desktop WireGuard trace is not a second iOS OpenVPN UDP reproduction, even though WireGuard also uses UDP.
- Treat emergency-connect `attempt.end result=success` separately from normal validated success. Verify the shipped `connectionType == .emergency` branch: it can finish immediately at NE `.connected` without running `pinIPAndTestConnectivity`. A later DNS/API timeout can therefore coexist with emergency success.
- Verify actual node selection after `Trying with next node`. The pinned/forced-node return can precede `getRandomServer`'s failed-host filter; a log may mark a node failed and immediately select the same pinned hostname. This explains ineffective retry, not the original data-path failure.
- Keep BridgeAPI token timeouts separate from the connectivity probe. Trace `getIp(usePingTest: true)` into `api.pingTest`; temporal overlap does not prove token-fetch failure caused probe failure. DNS-resolution success alone, especially at cache-like timings, does not prove unrestricted tunnel traffic.

## Distinguish network cause from client weaknesses

A hotspot can be the trigger while the client still has fixable behavior:

1. Starting validation within milliseconds of `.connected` can create false WireGuard failures.
2. Three retries separated by only 500 ms may all occur before route/handshake readiness when failures are immediate.
3. IKEv2 DNS success followed by repeated TLS timeouts suggests a persistent data-plane problem; adding only a small delay is insufficient.
4. During validation failure, the OS tunnel may still be `.connected`. A generic protocol refresh can then mark the same protocol both failed and connected.
5. Retrying another UDP-based protocol or another node is low-value when evidence points to transport policy rather than node health.

## Bounded fix directions

Prefer small, separable changes:

- Treat `.connected` as **tunnel established**, not app connection success. Publish connected success only after data-plane validation.
- Give WireGuard a short bounded readiness grace and increasing validation backoff; do not blindly extend every timeout.
- On terminal validation failure, stop/disable the tunnel and wait for `.disconnected` before protocol-state refresh.
- Preserve `fail` over stale NE `.connected` while the active attempt is failing/disconnecting.
- Classify validation errors (`no_route`, DNS, TCP connect, TLS timeout) with elapsed time since tunnel connection; keep fields privacy-safe.
- After repeated UDP-tunnel data-plane failures, prefer a TCP-capable fallback instead of walking every UDP transport first. Do not globally reorder without evidence.
- Do not globally lower WireGuard MTU from one incident. Use a reduced-MTU diagnostic build; IKEv2 may require server/path handling or TCP fallback because the system tunnel is not controlled like WireGuard.

## Decisive test matrix

On the same device and hotspot:

1. Test WireGuard, IKEv2, OpenVPN UDP, and OpenVPN TCP separately—“OpenVPN works” is insufficient without transport.
2. Repeat the same server/protocol on cellular or a known-good Wi-Fi.
3. Retry on the hotspot after force-quit and VPN-profile recreation; recovery implicates stale app/NE state.
4. Toggle Allow LAN only as a controlled diagnostic for `includeAllNetworks`/local-route policy.
5. Test WireGuard with a reduced MTU build.
6. Capture server-side handshake/data counters or an authorized AP packet trace when possible.

If only UDP outer transports fail while TCP works, the network is the primary cause; the product fix is graceful, transport-aware fallback and accurate state—not pretending the hotspot can carry blocked UDP.
