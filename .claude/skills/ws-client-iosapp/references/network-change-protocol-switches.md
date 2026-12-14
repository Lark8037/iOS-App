# Network-change protocol-switch investigations

Trace `ConnectionViewModel.refreshConnectionFromNetworkChange()` alongside `ProtocolManager` and foreground health checks before attributing OpenVPN-to-WireGuard switching to tunnel failure. The legacy network-name observer can deliberately disconnect a connected tunnel and refresh protocols with both reset and reconnect enabled; Auto then loses the temporary picker selection.

A successful foreground connectivity test followed by `refreshConnectionFromNetworkChange 1 for getNextProtocol` identifies this route, not timeout/countdown failover. Compare the exact reported build; do not claim healthy connections are preserved based only on ProtocolManager's connected-protocol priority.

Keep logged `connection_type=user` separate from proof of a human tap: this automatic reconnect route also uses that enum. Report log timestamps without assuming timezone and omit account/network identifiers from Slack summaries.

## Manual protocol/port change as `.user`

Before routing a manual change through `.user`, check two traps:

- `ProtocolManager.onUserSelectProtocol` never writes the chosen port. The `ConnectionOrchestrator` `connectionProtocolSubject` sink also skips the reconnect when the connected protocol name matches, without comparing ports. A port-only change is dropped silently.
- `checkShouldShowPreferredProtocol` returns early unless the attempt is `.failover`, so moving a change path to `.user` drops the preferred-protocol prompt.

Fix both in a change-scoped entry point that writes the port and uses `forceReconnect`, and carry per-request provenance. Do not widen the shared guard, which `refreshProtocols(shouldReconnect: true)` callers depend on. Never gate on `isFromProtocolChange`/`isFromProtocolFailover`: nothing resets them on Neo. Plan of record: `docs/neo/plans/M8-change-protocol-drawer.md`.
