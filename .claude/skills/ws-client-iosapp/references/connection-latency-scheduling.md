# Connection and latency scheduling

Latency scans need one bounded scheduler, explicit concurrency, hard timeouts, cancellation, and stale-versus-unknown semantics. At audited `main`, the hardened scheduler remained unmerged: current code still used a plain `isLoadingLatency` guard, recursive startup delay, 20-wide batches, a task-group pseudo-timeout, and did not retain/cancel `WSNetCancelableCallback`. The old one-shot trigger explanation was stale because pingable datacenter publishes re-armed through a throttle. Treat branch implementations as proposals until merged.

A broad scheduler rewrite (callback cancellation, queueing, concurrency and sorting in one MR) was rejected in favour of a narrow trigger fix; keep later defects bounded to their proven failure path unless separate scheduler evidence reopens that design.

## VPN transition during a full latency scan

A start-only `!vpnStateRepository.isConnected()` check does not protect a scan. `isConnected()` is true only for `.connected`, so a run may start while `.connecting` or `.disconnecting`, or start disconnected and continue after the tunnel connects. In the audited implementation, each `performPing` persisted immediately, then `loadLatency()` unconditionally published `latencyUpdatedTrigger` and recalculated Best Location. This can mix direct-route and VPN-egress measurements in the durable cache and select a location near the VPN exit rather than the device.

For this failure class:

1. Reconstruct one timestamped run from `Attempting to update latency data` through tunnel state changes, `Successfully updated latency data`, Best Location selection, and save.
2. Require the full-location run to remain disconnected for its entire lifetime—not merely at entry and exit. A disconnected→connected→disconnected cycle during one run is still invalid.
3. Stage datacenter ping results in memory. Do not overwrite durable ping rows as individual callbacks finish.
4. Invalidate the run on any non-disconnected VPN transition; after all callbacks settle, discard staged results if invalidated or no longer disconnected.
5. Only a valid run may persist rows, publish `latencyUpdatedTrigger`, refresh Best Location, and log success. Preserve the previous valid cache and Best Location on discard.
6. Keep static-IP/custom-config behavior separately scoped unless evidence shows the same product contract applies; do not broaden a full-location fix by accident.
7. Test with delayed pings: flip VPN state while the batch is in flight and assert no durable rows, latency publication, or Best Location save changed; also prove an uninterrupted disconnected run commits normally. Physical-device protocol/location switching remains the Network Extension acceptance gate.

A final connected-state check alone fixes only the common disconnected→connected reproduction; it does not prove the stronger full-run invariant. Likewise, cancelling callbacks without staging does not undo rows already persisted.

## Disconnect-triggered refresh

For the agreed disconnect-refresh contract, debounce for five continuous seconds disconnected before launching the full scan. Apply the debounce **before** filtering to disconnected events: filtering first hides reconnect events from the timer and lets an obsolete disconnected event fire. Deduplicate the disconnected Boolean before debouncing so repeated metadata/status notifications do not postpone the scan indefinitely.

Observe raw `vpnInfo` states for this timer. `getStatus()` is a presentation stream with a 100 ms debounce plus configuration-state mapping; it can hide a brief connecting→disconnected transition that must restart the full timer. Preserve initial-emission/startup behavior and keep the existing single-flight gate and immediate non-disconnected cancellation separate from this delayed trigger. Do not resurrect a generation counter or broad scheduler to add the debounce.

Test the real repository trigger with raw VPN publications, not only `MockVPNStateRepository.simulateStatusChange`: that helper updates its separate status publisher but does not publish `vpnInfo`. Add a test-local helper instead of changing the shared mock's pre-seeded protocol/state behavior. Cover stable disconnect, duplicate notifications, reconnect suppression and a brief reconnect requiring a new full delay. State that five seconds is the pre-scan delay, not total collection time; other existing triggers are unchanged unless explicitly included in scope.

## Re-sort after latency publication

Treat location order and latency display as data/state pipelines, not view-only sorting. Verify app and tvOS consumers, cache state, cancellation on lifecycle changes, and behavior when all probes time out. On the audited legacy iOS path, `sortLocationListUsingUserPreferences` ran when `loadLocationsTable` handled a location-list or preference emission, while `latencyUpdatedTrigger` only reached `reloadData()`. Reloading cells does not recompute the country/datacenter order, so a successful new scan can leave the visible list ordered by the prior latency snapshot until another list event occurs.

When latency is the selected order, recompute the list from the newly published snapshot rather than only repainting rows. Preserve expanded sections, selection, and scroll state; add an observable test that changes latency values, emits the real completion signal, and verifies reordered data without a separate location-list emission. Keep this UI ordering defect distinct from VPN-contaminated cache/Best Location selection when triaging evidence.
