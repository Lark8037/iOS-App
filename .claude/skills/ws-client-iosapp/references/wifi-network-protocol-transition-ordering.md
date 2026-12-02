# Wi-Fi protocol transition ordering and lifecycle

Use this when iOS reuses the previous protocol, ignores a per-network preferred protocol, or starts competing connect/disconnect attempts while moving between saved secured/unsecured Wi-Fi networks.

## Separate the failure classes

1. **Publication ordering:** `ConnectivityManager`, `WifiNetworkRepository`, and `WifiManager` must expose the same destination SSID before protocol/credential consumers run.
2. **Protocol provenance and selection:** `ProtocolManager` must know whether the active protocol came from a network-scoped one-off, an enabled destination preference, Manual mode, or normal Auto priority.
3. **Lifecycle execution:** after the destination and protocol decision are coherent, `ConnectionViewModel` (or its successor) performs the requested keep/disconnect/reconnect action without duplicating protocol policy.

Fixing publication ordering alone is not a lifecycle fix. It can make a downstream policy bug deterministic—for example, exposing an unsecured destination sooner to code that disconnects and then reconnects.

## Verify legacy semantics from live source

Names are misleading; trace callers before changing them:

- UI mapping and on-demand rules have historically treated `WifiNetworkModel.status == false` as secured/auto-secure and `status == true` as unsecured/no-auto-connect.
- `WifiManager.isConnectedWifiTrusted()` has historically behaved like “current Wi-Fi permits a user-requested one-time connection,” despite its name. Do not invert it from the name alone.
- Raw `preferredProtocol` and `preferredPort` values remain populated when preference is disabled. Only `preferredProtocolStatus == true` makes them policy.

Cross-check `NetworkSettings*ViewModel`, repository writes, `VPNManager.getOnDemandRules()`, `ConnectionViewModel`, and `ProtocolManager` before relying on a Boolean.

## Publication-order invariant

Inside the combined saved-network/connectivity subscriber:

1. Convert the latest saved networks and publish trust/security status.
2. Match `appNetwork.name` and assign `connectedSecuredNetwork` synchronously.
3. Refresh selected/preferred protocol state from that assigned network.
4. Only then create/touch an unknown network.

Do not refresh selected preferences first and defer the connected-network assignment with `DispatchQueue.main.async`; that exposes the previous SSID while protocol and credential consumers react to the destination.

## Ownership and one-off provenance

`ProtocolManager` owns which protocol should be used and why it is first in priority: one-off user choice, enabled destination preference, Manual mode, Auto/good protocol, or failover. `ConnectionViewModel` owns execution of the resulting connection lifecycle; it must not reconstruct protocol policy by comparing `preferredProtocolStatus`, protocol, and port itself.

Before fixing a transition, verify the lifetime of the one-off choice. In the audited legacy path, the one-off existed only as `ProtocolManager.userSelected`, while `onConnectStateChange` cleared that value on every state change. `VPNConnectionInfo` retained the resulting protocol and port but not the selection origin or source SSID. That loss of provenance tempted downstream view-model code to infer policy from values alone.

Keep a narrow network/attempt-scoped representation of the active one-off selection in `ProtocolManager` until the transition owner consumes it. On destination-SSID change, invalidate the previous network’s one-off, recompute the destination protocol from its enabled preference or Auto/Manual rules, and expose only the resulting keep/replace decision through the existing connection boundary. Do not move the preferred-protocol matrix into the view model as compensation.

## Lifecycle trace

Trace one transition end to end:

1. `ConnectivityManager.network` publishes the destination.
2. `WifiManager` records the destination before exposing its selected/preferred state.
3. The connection layer reports the destination transition and current VPN state to `ProtocolManager` without interpreting protocol priority.
4. `ProtocolManager` consumes the previous selection provenance, invalidates a one-off scoped to the old SSID/attempt, and determines whether the active protocol can remain or must be replaced by the destination’s enabled preference or normal priority order.
5. `ConnectionViewModel` (or its successor) performs only the resulting lifecycle action: keep, disconnect, or disconnect then reconnect.
6. When replacing, disable the old profile/on-demand connection before asking `ProtocolManager` to publish the refreshed protocol and reconnect request.
7. Confirm `connectionProtocolSubject` causes at most one app-side attempt.

Also inspect `ProtocolManager.onConnectStateChange`, `VPNStateRepository.untrustedOneTimeOnlySSID`, `VPNManager.simpleEnableConnection`, `disconnectFromViewModel`, and on-demand rules. A system on-demand start and app-side reconnect can otherwise compete.

## Destination matrix

| Destination | Current state | Action |
|---|---|---|
| Unsecured | connected / connecting / reasserting | Disconnect, reset, no reconnect |
| Unsecured | disconnected | Stay disconnected |
| Secured, enabled preferred matches active protocol+port | connected / connecting / reasserting | Keep connection |
| Secured, enabled preferred differs | active or disconnected | Disable old profile, reset override, reconnect with preferred |
| Secured, preferred disabled | active or disconnected | Disable old profile, reset override, reconnect through Auto |
| Any | disconnecting / invalid | Do not start a competing transition |

Keep the repository-settings observer that handles changing the current network’s auto-secure setting unless another live owner replaces it. A network-list mutation and an SSID transition are different events.

## Regression proof

Publication test:

- exercise real `WifiManagerImpl` with two saved SSIDs;
- assert connected SSID and preferred protocol/port switch together;
- use a private target-local fixture if an existing mock file is not in the PBX sources phase.

Lifecycle tests:

- one-time IKEv2 override → unsecured: disconnect, no reconnect;
- unsecured → secured with preferred disabled: reconnect through Auto, not old IKEv2;
- secured with matching enabled preferred: no churn;
- secured with different enabled preferred: reconnect with that preference;
- stale profile already connecting: stop it before one replacement attempt;
- direct Wi-Fi-to-Wi-Fi and transient Wi-Fi→cellular→Wi-Fi handoffs.

Assert observable disconnect/reconnect counts where feasible. A test that only checks `WifiManager.selectedPreferredProtocol` does not prove lifecycle behavior. Run the named tests locally in Xcode, then confirm they executed in the exact-head `UnitTest` trace and require physical-device secured → unsecured → secured QA; simulators cannot prove Network Extension/on-demand behavior.

## Review boundary

Do not tell the reporter the preferred-protocol lifecycle is fixed when the patch only changes SSID publication order. State the exact boundary, keep the issue in testing, and only claim the full result after the physical-device matrix passes. Prefer direct invariants over actors, queues, or speculative single-flight coordination unless evidence proves another overlap.