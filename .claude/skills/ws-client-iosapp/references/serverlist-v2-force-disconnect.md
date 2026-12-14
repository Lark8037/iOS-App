# Serverlist-v2 force-disconnect handling

Use this when iOS/tvOS must consume the compact inventory-v2 node drain flag `fd=1`, prevent new selection, and evacuate an active connection.

## End-to-end path

```text
inventory-v2 full `servers[]` or Session delta `enabled[]`
→ `ServerMachineModel`
→ Realm / GRDB server-machine persistence
→ `LocationListRepository` merge and datacenter publication
→ `ConnectionViewModel` drain check
→ `ConfigurationsManager` candidate selection and reconnect
```

The backend contract is compact and optional:

- `fd: 1` means the node is draining and must not receive a new connection.
- Omitted `fd` preserves normal behavior.
- Do not decode this as the legacy verbose `force_disconnect` key.

## Historical trap

The pre-serverlist-v2 model carried `NodeModel.forceDisconnect`. Its random-node path removed draining nodes, and `LocationsManager` tried to reconnect when the selected best node became forced-disconnect. The serverlist-v2 migration replaced node groups with `ServerMachineModel` but did not carry this field or behavior forward. Reconstruct the required semantics from current models and connection ownership rather than restoring deprecated location types.

## Minimal client implementation

1. Add a Boolean drain field to `ServerMachineModel` and decode `fd == 1`; default to `false` when absent.
2. Preserve the field through every constructor/projection and the active GRDB store:
   - Do not add it to legacy Realm `ServerMachineObject` or create a Realm schema migration when Realm is only the migration source on the target branch.
   - In `ServerMachineModel(from: ServerMachineObject)`, default it to `false` because legacy Realm rows cannot contain the field.
   - Add it to `ServerMachineRecord`, with an additive GRDB migration defaulting already-created rows to `false`.
3. Treat Session `enabled[]` entries as upserts by server ID. Remove an existing row with the same ID before appending the hydrated replacement; otherwise an `fd` update leaves both the stale unflagged row and the draining row, and selection can reuse the stale copy.
4. Filter draining servers **before** forced-host, pinned-host, failed-host, weighted, or random selection. Filtering only the random branch allows forced or pinned preferences to reconnect to the drained node.
5. Identify the exact active normal server through the persisted hostname selected during configuration (`Preferences.getLastNodeIP()` at the audited architecture). Do not compare inventory hostnames with `VPNConnectionInfo.server` without tracing the protocol: that field is generally an endpoint IP for WireGuard/IKEv2/OpenVPN.
6. React only when the connected hostname itself is flagged:
   - if the same datacenter has another eligible server, keep the selected datacenter and rebuild the connection;
   - if it has no eligible server, move to an eligible sister/fallback datacenter before reconnecting;
   - a draining node elsewhere must not disturb the current connection.
7. Keep static-IP/custom-config behavior separate. Static-IP models have their own legacy `force_disconnect` shape and are not evidence that serverlist-v2 parsing is complete.

Use the canonical `serverListSubject` publication as the trigger when the repository publishes merged datacenter/location views before it. This fires after both full and delta inventory merges while guaranteeing observers see the fresh attached-server view. Avoid adding another observer or coordinator unless current source proves that publication is insufficient.

## Delivery prerequisite

Client correctness starts only after the updated node reaches the app. Prompt evacuation also depends on the backend publishing the flag through Session deltas and inventory, for both setting and clearing it. Confirm that with the backend team before claiming immediate effect.

## Focused verification

Cover observable behavior rather than private helper details:

- decode `fd: 1` as true and omitted/zero as false;
- preserve the field through full-list and Session-delta repository updates;
- legacy Realm conversion defaults the flag to false; the active GRDB store round-trips true and false, including migration from the previous schema;
- forced, pinned, weighted, and random selection all reject draining nodes;
- a flagged active hostname causes one reconnect to a different eligible node;
- a flagged non-active hostname causes no reconnect;
- no eligible node in the current datacenter selects an eligible fallback;
- omitted `fd` leaves existing connection and selection behavior unchanged;
- the affected schemes build and the focused suites pass locally in Xcode, then exact-head lint, unit, iOS build, and tvOS build pass; Network Extension evacuation still requires physical-device validation (ask the device's owner first).

## Temporary client-only testing without backend access

When the tester cannot obtain an operator-controlled node, do not treat staging as sufficient: its flag mutation still needs control. With explicit authorization, isolate a temporary `#if DEBUG` helper, its tests and instructions in one revertible commit on the feature MR. Remove it after device testing, not before the tester has used it.

Keep simulated drain state in a memory-only projection over canonical inventory. Decode integer `fd=1` and share the production server-ID upsert/publication path, but never save synthetic flags or advance the real server revision. Reapply the projection to fresh real data rather than retaining stale addresses. Reset must expose the latest real inventory and preserve genuine backend flags; restart must clear the simulation. Test these boundaries with a real in-memory GRDB database, including a real delta arriving during simulation.

Provide current-node, unrelated-peer, current-datacenter, status and reset commands. Select only real inventory nodes, report the selected hostname and replacement availability, and refuse evacuation scenarios without a healthy replacement. Require a stable normal connection first; a persisted last-selected hostname is not proof of a currently established tunnel. Datacenter scenarios based on IDs only affect their initial snapshot, not later server additions.

LLDB-invoked work must enqueue asynchronously and run after `continue`; synchronously waiting on the inventory queue can deadlock while another thread is paused. Document the required DEBUG scheme, module imports, repository resolution, `Task` invocation, resume step and cleanup. Re-resolve account-scoped debugger references after logout/login. Passing native XCTest/builds proves code execution and compilation, not the physical-device LLDB workflow or real tunnel transition; report those manual validation gaps explicitly. Keep backend cache/revision/network delivery verification separate from client-only simulation.
