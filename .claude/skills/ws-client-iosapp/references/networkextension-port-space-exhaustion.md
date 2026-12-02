# NetworkExtension Mach-port exhaustion triage

Use this for foreground app termination with `EXC_RESOURCE / PORT_SPACE`, especially when the triggered stack is on `ne_session queue` under `NEVPNConnection` or `libsystem_networkextension`.

## Evidence classification

Extract from the resource report before reading incidental app activity:

- exact app version/build, OS, device class and process role;
- process launch and capture times;
- termination namespace, indicator and port limit;
- triggered queue and complete triggered-thread stack;
- whether an app-owned frame participates in the failing operation;
- memory summary, to distinguish port exhaustion from Jetsam;
- local-log evidence of process initialization after the capture time, which supports kill-and-relaunch.

A stack ending in `mach_port_construct` / `_xpc_mach_port_allocate` / `xpc_connection_send_message_with_reply` shows where the process finally failed to allocate a reply port. It does **not** by itself identify which earlier call leaked or retained ports. Phrase this as accumulated NetworkExtension/XPC pressure unless stronger lifecycle evidence identifies ownership.

Map the displayed build number to the exact release SHA (see `testing-ci-release.md`, "Mapping a build number to a commit"). Confirm which earlier mitigations are ancestors of that SHA before claiming persistence after a fix.

## App-owned XPC call inventory

Trace every operation that creates, refreshes, queries or replaces NetworkExtension objects:

- `NETunnelProviderManager.loadAllFromPreferences`;
- `NEVPNManager.loadFromPreferences`;
- save/remove/reload sequences;
- `NEVPNConnection.status` and status notifications;
- `fetchLastDisconnectError`;
- tunnel start/stop;
- cached-manager replacement and object lifetime.

Record caller cadence and overlap, not only call sites. In particular, inspect timer callbacks and tasks launched from them. Actor/main-queue execution does not serialize unstructured tasks across suspension points.

### Disconnect-error polling smell

Apple DocC describes `fetchLastDisconnectError` as retrieving the most recent error that **caused the VPN to disconnect**. Treat subsecond polling while a tunnel is still connecting as an XPC-pressure candidate:

- a 500 ms timer can issue 40 calls during a 20-second attempt or 60 during a 30-second attempt;
- a fresh untracked `Task` per tick permits in-flight overlap;
- repeated attempts accumulate pressure even when the final crash occurs later during an ordinary status notification or tunnel start;
- generic progress logging can overcount ticks when one timer iteration emits more than one publisher value. Map log emissions back to source before estimating calls.

The smallest first mitigation is normally:

1. keep the existing polling cadence and read `connection.status` once per tick;
2. do not query the last disconnect error while status is `.connecting` or `.reasserting`;
3. cancel the timer and fetch the error once when a non-disconnected status transitions to `.disconnected`; do not fetch when the first observed status is already `.disconnected` (that can surface a stale prior-attempt error);
4. retain one bounded lookup on timeout for attempts that never expose a transition;
5. enforce one terminal task/completion for the attempt, and keep progress emissions from waiting on the XPC request.

Test initial-disconnected, active-to-disconnected, and reconnect/disconnect-after-first-fetch sequences.

Preserve invalid-session/authentication handling and normal protocol failover. Do not add a coordinator, actor or manager-reload rewrite unless evidence still shows overlap after the polling path is bounded.

## Manager-load pressure

Fresh manager enumeration remains a separate candidate when lifecycle code repeatedly replaces `NETunnelProviderManager` objects. Distinguish:

- a lock that skips concurrent error lookups;
- a lock that protects only cached assignment;
- an initial-load task awaited by readers;
- actual deduplication of one in-flight `loadAllFromPreferences` operation;
- sequential fresh loads across foreground/session-failure events.

A burst of “skipping concurrent lookup” logs proves the lookup guard is active; it does not prove the one admitted operation is cheap or that sequential manager replacement is harmless. Rank this behind a directly observed high-frequency XPC caller when the latter provides the narrower fix.

## Verification and evidence boundary

- Add focused tests for status handling, one-shot error lookup and exactly-once completion where the existing seams permit it; do not add production abstractions solely for tests.
- Use physical-device Wi-Fi loss/recovery, foreground/background and repeated connect/fail cycles. Simulators cannot prove NetworkExtension behavior.
- Compare Apple-provided crash incidence after release. Do not add backend telemetry or automatic diagnostic upload.
- Keep the tracking issue open until incidence falls materially or a stronger root cause is established.

Use language such as:

> The report proves NetworkExtension/XPC port exhaustion and identifies the allocation that failed. The high-frequency disconnect-error query is the strongest app-owned pressure source, but the report does not prove Apple’s precise port-retention mechanism.

## Lesson from #1190

A TestFlight `PORT_SPACE` termination at the 131,072-port limit traced to one untracked `fetchLastDisconnectError` task per 500 ms tick (38 ticks logged as 76 progress lines); the polling path, not fresh-manager loads, was the narrower first fix.
