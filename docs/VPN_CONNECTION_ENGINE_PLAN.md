# Plan: the connection engine as a Swift package

**Status:** draft for discussion (2026-11-23).
**Spec it implements:** [`VPN_CONNECTION.md`](VPN_CONNECTION.md), the current behaviour, with the changes
listed in [§10](#10-behaviour-changes-to-decide).
**Parity test plan:** [`VPN_CONNECTION_ENGINE_TEST_PLAN.md`](VPN_CONNECTION_ENGINE_TEST_PLAN.md).
**Related:** ND-009 (one `VPNConnecting` protocol; a central implementation replaces the legacy
adapter), ND-012, ND-014, ND-020 (async managers, `ProtocolPlanner`), #1116, #1259.

This plan starts from how the connection should **behave**, not from today's classes. The goal is a
package that a host app (Windscribe, or a white-label brand) plugs in: it supplies a few capabilities,
and it gets back a VPN connection with clear states, events and logs.

---

## Contents

1. [Goals and non-goals](#1-goals-and-non-goals)
2. [The black box](#2-the-black-box)
3. [What it needs from outside (ports)](#3-what-it-needs-from-outside-ports)
4. [What it provides back](#4-what-it-provides-back)
5. [Architecture](#5-architecture)
6. [Concurrency: Swift 6, async, no blocked actors](#6-concurrency-swift-6-async-no-blocked-actors)
7. [Logging contract](#7-logging-contract)
8. [Package layout](#8-package-layout)
9. [Build plan](#9-build-plan)
10. [Behaviour changes to decide](#10-behaviour-changes-to-decide)
11. [Risks](#11-risks)
12. [Input needed](#12-input-needed)

---

## 1. Goals and non-goals

**Goals**

- **One owner of the connection inside the app process.** Every way of connecting (button, location
  change, failover, network change, server drain, foreground repair, emergency) goes through the same
  pipeline, with the policy chosen by the trigger.
- **A black box with a small surface:** commands in; state, events and logs out.
- **Behaviour that can be tested without a device.** Every rule from `VPN_CONNECTION.md` is either a pure
  function or a scenario test that runs against fakes and a test clock.
- **Swift 6 language mode, async/await only, no Combine, no Swinject, no UIKit/SwiftUI.**
- **No blocked actors and no blocked main thread** ([§6](#6-concurrency-swift-6-async-no-blocked-actors)).
- **Logs that answer "what happened and why"** for every attempt, in both the app and the tunnel
  ([§7](#7-logging-contract)).
- **Ready for white labels:** protocols, defaults, timeouts and copy come from the host.

**Non-goals (for this package)**

- The packet-tunnel providers themselves (the OpenVPN and WireGuard extensions). They stay as targets.
  They only share a small IPC module with the engine ([§8](#8-package-layout)).
- UI, alerts and copy. The engine emits typed events; the host decides how to present them.
- The networking library and API calls. The host supplies them through ports.

---

## 2. The black box

```
                 ┌──────────────────────── ConnectionEngine ────────────────────────┐
 Commands ─────▶ │ connect(request) · disconnect() · chooseProtocol() ·            │
                 │ cancelFailover() · reconcile(.foreground) · removeProfiles()      │
                 │                                                                   │
 Ports (host) ─▶ │ Tunnel · Network · Settings · Account · Catalog · Credentials ·   │ ─▶ state (snapshot + stream)
                 │ Probe · Bridge · Store · TunnelReports · Logger · Clock · Random  │ ─▶ events (one-shot, typed)
                 │                                                                   │ ─▶ protocol plan (for UI)
                 └───────────────────────────────────────────────────────────────────┘ ─▶ log events (structured)
```

### Example: `connect(to: location 42, using: WireGuard 443)`

1. **Checks.** It reads the account, settings and network through the ports. If a check fails, the
   call returns `.needsUser(.upgrade)` (or another needs-user case) and an event is emitted.
2. **Plan.** It works out the protocol (hydra may force WireGuard) and picks a server: weighted, and
   skipping servers that failed.
3. **Prepare.** It asks the Credentials port for the WireGuard registration and builds a
   `TunnelProfile`. This is a value type that the engine doesn't render into a system profile itself.
4. **Switch.** It asks the Tunnel port to apply that profile, disable the other profiles, and start
   the tunnel with the attempt id.
5. **Wait.** It awaits the tunnel's status stream, racing it against the deadline from the test
   clock.
6. **Test.** It calls the Probe port through the tunnel, then pins the IP through the Bridge port.
7. **Done.** The state becomes `.connected(verified: true)`, and the call returns `.connected`.

When a step fails, the failure is classified. The engine then retries, switches protocol, or stops,
and every decision is logged with the attempt id.

---

## 3. What it needs from outside (ports)

Every port is a `Sendable` protocol with `async` methods. Ports **must honour task cancellation**; a
cancelled attempt cancels whatever port call is in flight. The package ships a production
implementation of the system ports (`Tunnel`, `Network`). The host implements the rest. Test fakes
for all of them live in `ConnectionEngineTesting`.

| Port | Gives the engine | Implemented by |
| --- | --- | --- |
| `TunnelControlling` | Install, apply and start a profile; stop; disable all; remove all; status of each kind plus a status stream; the last stop error; set the auto-connect rules | package (`ConnectionEngineSystem`, NetworkExtension) |
| `NetworkMonitoring` | Current network (online, type, Wi-Fi name, private address?) plus a change stream | package (`NWPathMonitor` + Wi-Fi name from the host) |
| `ConnectionSettingsProviding` | A `ConnectionSettings` snapshot plus a change stream: mode, manual protocol/port, kill switch, LAN, anti-censorship, DNS, per-network rules (auto-secure, preferred protocol), pinned IPs, forced server, hydra profile | host (preferences) |
| `AccountProviding` | `AccountSnapshot` (logged in, status, Pro, privacy accepted), `canAccess(target)`, `refreshSession()` | host |
| `ServerCatalog` | Resolve a target into candidates (servers with weight, drain flag, pinned and forced hints), static IP nodes, custom config files, a fallback location, protocols with ports | host (server list store) |
| `CredentialsProviding` | WireGuard registration (`register(publicKey:forceRefresh:replaceOldestKey:)`), the WireGuard key, OpenVPN/IKEv2 credentials, the OpenVPN server template | host (API + keychain) |
| `ConnectivityProbing` | `testThroughTunnel()`, cancel-aware with its own budget | host (networking library tunnel test) |
| `NodeBridging` | `didConnect(nodeID:)`, `didDisconnect()`, `pinIP(_:)` | host (networking library bridge API) |
| `EngineStoring` | Memory that must survive a relaunch: the protocol that last worked and when, the last kind started, the last attempt id | host (app-group defaults) or package default |
| `TunnelReportReading` | What the extensions left behind: provider failure per attempt id, disconnect reason from the in-tunnel health check | package (`TunnelIPC`, app-group files) |
| `ConnectionLogging` | `log(_ event: ConnectionLogEvent)` | host (FileLogger) |
| `Clock` | `any Clock<Duration>` for deadlines and countdowns | `ContinuousClock` / `TestClock` |
| `RandomSource` | Randomness for server picks | system / seeded in tests |

`ConnectionEngineConfiguration` (host-provided values, the white-label knobs):

- the protocols supported, with their default order and ports;
- timeouts: tunnel start for each protocol, preparation, the failover countdown, how long the protocol
  that last worked is remembered;
- retry budgets;
- tunnel DNS defaults and the provider bundle ids;
- whether hydra is supported;
- the platform (`.iOS` / `.tvOS`); tvOS has no kill switch or LAN rules.

---

## 4. What it provides back

### Commands

```swift
public actor ConnectionEngine {
    public init(ports: ConnectionPorts, configuration: ConnectionEngineConfiguration)

    /// Loads installed profiles, starts observing tunnel/network/settings and reconciles state. Call once.
    public func start() async

    /// Runs one connect intent to a terminal outcome. A newer connect or a disconnect cancels it.
    /// Cancelling the calling task does not cancel the connect; call `disconnect()` for that.
    @discardableResult
    public func connect(_ request: ConnectRequest) async -> ConnectOutcome

    public func disconnect(_ trigger: DisconnectTrigger) async
    public func chooseProtocol(_ choice: ProtocolPort) async      // protocol switch popup
    public func cancelFailover() async                            // popup dismissed
    public func reconcile(_ trigger: ReconcileTrigger) async      // .launch, .foreground
    public func removeProfiles() async                            // logout

    // Read side, never suspends and never touches the actor:
    public nonisolated var state: ConnectionState { get }
    public nonisolated func states() -> AsyncStream<ConnectionState>
    public nonisolated func events() -> AsyncStream<ConnectionEvent>
    public nonisolated var protocolPlan: ProtocolPlan { get }
    public nonisolated func protocolPlans() -> AsyncStream<ProtocolPlan>
}
```

```swift
public struct ConnectRequest: Sendable {
    public var target: ConnectionTarget        // .location(id) · .staticIP(id) · .customConfig(id) · .emergency(EmergencyProfile)
    public var protocolChoice: ProtocolChoice  // .plan (first in plan) · .specific(ProtocolPort)
    public var trigger: ConnectTrigger         // .user · .locationChange · .failover · .networkChange · .serverDrained
                                               // · .foregroundRepair · .privacyAccepted · .emergency
    public var options: ConnectOptions         // .replaceOldestWireGuardKey, .oneTimeOnUntrustedNetwork
}
```

Policy comes from the trigger, not from which code path happened to start the connect:

| Trigger | Access checks | Same-protocol retry | Protocol failover | Connectivity test | Pin IP |
| --- | --- | --- | --- | --- | --- |
| `user`, `locationChange`, `privacyAccepted` | yes | yes | yes | yes | yes |
| `failover` | yes | no | yes | yes | yes |
| `networkChange`, `serverDrained` | yes | yes | yes | yes | yes |
| `foregroundRepair` | yes | yes (another server) | **to decide** ([§10](#10-behaviour-changes-to-decide)) | yes | yes |
| `emergency` | no | no | no | no | no |

### State

```swift
public enum ConnectionState: Sendable, Equatable {
    case disconnected(last: ConnectOutcome?)
    case connecting(AttemptInfo)               // stage: .checking .preparing .switchingProfiles .starting
    case testing(AttemptInfo)
    case connected(ConnectionInfo)             // target, protocol, port, server (redacted), verified, origin: .app/.system
    case disconnecting
    case failoverPending(next: ProtocolPort, deadline: ContinuousClock.Instant)
}
```

The state reflects the **system's** tunnel status. It can become `.connected(origin: .system,
verified: false)` without any command, for example when the OS connects on its own. Any sticky app
state gives way to the status the tunnel reports (ND-009 boundary note).

### Outcomes and events

```swift
public enum ConnectOutcome: Sendable, Equatable {
    case connected(ConnectionInfo)
    case cancelled
    case needsUser(UserAction)        // .upgrade .acceptPrivacy .enterCredentials(configID) .confirmKeyReplacement
                                      //  .switchToAutoMode .logIn
    case failed(ConnectionFailure)    // reason + stage + evidence, already acted on (retry/failover done)
}

public enum ConnectionEvent: Sendable, Equatable {
    case needsUser(UserAction)
    case noInternet
    case authenticationFailed
    case hydraUnreachable(entry: String)
    case hydraNeedsWireGuard(location: String)
    case protocolSwitchOffered(next: ProtocolPort, countdown: Duration)
    case allProtocolsFailed
    case pinFailed
    case preferredProtocolSuggested(ProtocolPort)
    case logoutRequired
    case connectionMilestone(count: Int)           // the host decides on push/Siri/review prompts
    case locationUnavailable(fallback: ConnectionTarget?)
}
```

---

## 5. Architecture

The recommended shape is **ports and adapters around an actor that owns a state machine, with the
connect attempt as a structured async pipeline and the rules as pure functions.**

```
┌──────────────────────────────── ConnectionEngine (actor) ─────────────────────────────────┐
│  ConnectionMachine (pure)        state + event → state + [Effect]; rejects invalid moves   │
│  current attempt: Task + generation number                                                 │
│  Broadcasters (Mutex-backed)     state · events · plan                                     │
└───────────▲──────────────────────────────────────┬───────────────────────────────────────┘
            │ report(event, generation)            │ spawn / cancel
┌───────────┴──────────────────────────────────────▼───────────────────────────────────────┐
│  AttemptRunner (nonisolated, Sendable)   checks → plan → prepare → switch → start → wait → test → pin
│     uses pure policies:                                                                    │
│     AccessPolicy · ProtocolPlanner · ServerSelector · HydraPolicy · ProfileBuilder         │
│     (OpenVPN editor, WireGuard config, tunnel settings, auto-connect rules) ·              │
│     FailureClassifier · RecoveryPolicy (retry / failover / stop)                           │
└────────────────────────────────────────┬─────────────────────────────────────────────────┘
                                         │ async port calls
                                  Ports (host / system adapters)
```

Why this shape:

- **The state machine is the single place that decides what's allowed:** you can't be "connected"
  without a tunnel `connected` status, and a stale attempt can't overwrite a newer one. It's a pure
  `reduce`, so every transition is a unit test.
- **The attempt is plain async code:** reads top to bottom like §8 of the behaviour doc, and
  cancellation is structured. Writing every step as a state-machine effect would be harder to read
  and gains nothing.
- **Rules are pure functions** with no ports, clock or I/O, so they're cheap to test exhaustively.
  `ProtocolPlanner` from #1261 is reused as-is.
- **Ports keep the engine free of NetworkExtension, WSNet, storage and UI.** That's what makes it a
  package, white-label friendly, and testable on the simulator.

Alternatives considered:

- **A fully reducer-driven design** (TCA style, every step an effect). Rejected: it's verbose for a
  linear pipeline and spreads one attempt across many events.
- **`@MainActor` engine.** Rejected: the main thread would have to wait on tunnel and network work.
- **Several actors** (one each for protocol, server and tunnel). Rejected: invariants across them need
  cross-actor transactions; the rules are pure and need no actor.
- **One class with locks.** Rejected: it doesn't fit Swift 6, and it's easy to hold a lock across an
  `await`.

---

## 6. Concurrency: Swift 6, async, no blocked actors

Package settings: `swift-tools-version: 6.0`, `swiftLanguageModes: [.v6]` (complete checking), and
platforms iOS 18 / tvOS 18 (`Synchronization.Mutex`). The package uses no Combine and no
`DispatchQueue`.

### Rules (enforced by review, and by a lint rule where possible)

1. **Actors only coordinate; they never wait on the outside world in a way that blocks.** The engine
   actor's methods do bookkeeping and return, or suspend on `await`. They never use
   `DispatchSemaphore`, `.sync`, `Thread.sleep`, `usleep`, `RunLoop`, or busy polling.
2. **Long work runs off the actor.** The attempt runs in a child `Task` executing `nonisolated` code,
   and reports back with `await engine.report(event, generation:)`. Commands are never queued behind
   a running attempt: `disconnect()` cancels it immediately.
3. **Every report carries an attempt generation.** After each `await` the actor's state may have
   changed (reentrancy), so a report from an attempt that was replaced is ignored and logged. There
   is never an "assume nothing changed across await" assumption.
4. **Waiting is event-driven.** The tunnel status comes from an `AsyncStream`; deadlines use
   `withDeadline(clock:)`, which races the work against `clock.sleep` in a task group. This replaces
   today's 0.5 s timer polling and the 5 s "wait for disconnect" loops.
5. **Synchronous reads use a `Mutex`, and the lock never spans an `await`.** The
   `state`/`protocolPlan` snapshots and the broadcaster continuation lists are `Mutex`-protected, and
   only copy in and out. UI reads never hop onto the actor.
6. **Non-Sendable system objects never leave their owner.** `NEVPNManager` and
   `NETunnelProviderManager` live inside the `SystemTunnelController` actor. Only value types cross,
   so there's no `@unchecked Sendable`. Any exception needs a comment with its reason.
7. **Ports must not block their caller.** Completion-handler APIs are wrapped once with
   `withCheckedThrowingContinuation`, resumed exactly once, and with cancellation handlers where the
   API supports them. A synchronous system call that can block (keychain, file I/O) runs in
   `nonisolated` code, never on the engine actor or the main actor.
8. **CPU work is off the actors:** OpenVPN template patching, WireGuard config rendering, key
   derivation. It's done in the `nonisolated` attempt code.
9. **Streams don't build up stale values.** State and plan streams use `.bufferingNewest(1)` and yield
   the current value first. The event stream uses a bounded buffer, and a dropped event is logged.
   `onTermination` removes the subscriber synchronously through the `Mutex`, not with an actor hop.
10. **No `Task.detached`, and no fire-and-forget `Task {}` without an owner.** Long-lived observation
    tasks (tunnel status, network, settings) are owned by the engine and cancelled in `stop()`/`deinit`.
11. **Main-actor hops happen only in host adapters** (UI view models), never inside the package.

### Verifying it

- Thread Sanitizer on the package tests in CI.
- A "blocked actor" test: a fake port that never returns. `disconnect()`, `state` and `events()` must
  still respond within a few milliseconds of test-clock time.
- An instrumented build on device: a signpost for every engine method. On the main thread, no engine
  call may take longer than 1 ms.

---

## 7. Logging contract

Logging is part of the engine's output, not an afterthought. The engine emits `ConnectionLogEvent`
values, and the host writes them (FileLogger, `key=value`). Scenario tests **assert on the log
events**, so the contract can't silently regress.

```swift
public struct ConnectionLogEvent: Sendable {
    public let attemptID: AttemptID          // one per connect intent; also passed to the tunnel
    public let tryNumber: Int                // 1, 2… within the attempt
    public let stage: Stage                  // see table
    public let result: Result                // .started .success .failure .skipped .cancelled .decision
    public let elapsed: Duration?            // for this stage
    public let fields: [String: LogValue]    // LogValue redacts IPs, hosts and usernames by type
    public let level: Level                  // .info or .error only; the engine emits nothing at debug
}
```

| Stage | Logged when | Required fields |
| --- | --- | --- |
| `attempt.start` | a command is accepted | trigger, target (id + kind), protocol choice, settings summary (kill switch, LAN, mode, anti-censorship), network type |
| `checks` | the access checks finish | result, the failed check if any |
| `plan.protocol` | the protocol is chosen | chosen protocol and port, why (manual / preferred / one-off / good / default / hydra), the full ordered list |
| `plan.server` | the server is chosen | how (forced / pinned / weighted), excluded failed count, candidates count, server (redacted) |
| `prepare` | the config is built | protocol, registration decision (`cached` / `refresh` + reason), duration |
| `profile.apply` | profiles are switched | kind, others disabled, kill switch / LAN / auto-connect rules applied |
| `tunnel.start` | the tunnel starts | kind, attempt id handed to the tunnel |
| `tunnel.status` | each tunnel status change during the attempt | status, elapsed |
| `test` | the connectivity test runs | result, duration |
| `pin` | the IP is pinned | result |
| `failure` | any failure | reason, stage, evidence (system domain/code, provider error, disconnect reason) — **read before teardown** |
| `recovery` | the engine decides what to do next | `retry(server/refresh)` / `failover(next)` / `stop` / `needsUser(action)`, and why |
| `user.outcome` | something is shown to the user | the event emitted (`protocolSwitchOffered`, `needsUser(.upgrade)`…) |
| `attempt.end` | the command finishes | outcome, total duration, number of tries |
| `reconcile` | launch / foreground / system status | what was found and what was done (`repair`, `clearKillSwitch`, `nothing`) |
| `stale.ignored` | a report from a replaced attempt arrives | its generation |

**Tunnel side** (through `TunnelIPC`): every extension logs `provider.start origin=app|system
attempt_id=…`, `provider.ready`, `provider.failure reason=…` and `healthcheck result=… reason=…`.
OpenVPN gets the attempt id through the `startTunnel(options:)` call, as WireGuard does today. IKEv2
can't receive options, so its attempts are matched by time only.

Never log keys, credentials, auth hashes or configs. IPs and hosts are redacted by the `LogValue`
type, not by remembering to call `.redacted`.

---

## 8. Package layout

The package lives in-repo at `Packages/ConnectionEngine` as a local package (to confirm,
[§12](#12-input-needed)).

```
Packages/ConnectionEngine/
├── Package.swift                         // tools 6.0, Swift 6 mode, iOS 18 / tvOS 18
├── Sources/
│   ├── ConnectionEngine/                 // no NetworkExtension, no WSNet, no UI
│   │   ├── Engine/                       // ConnectionEngine actor, AttemptRunner, Broadcaster, withDeadline
│   │   ├── Machine/                      // ConnectionMachine (pure reducer), ConnectionState, events
│   │   ├── Policies/                     // AccessPolicy, ProtocolPlanner, ServerSelector, HydraPolicy,
│   │   │                                 // FailureClassifier, RecoveryPolicy, TunnelSettingsPolicy,
│   │   │                                 // AutoConnectRules, OpenVPNTemplate, WireGuardConfig
│   │   ├── Model/                        // ConnectRequest, TunnelProfile, ServerCandidate, failures…
│   │   ├── Ports/                        // the protocols in §3
│   │   └── Logging/                      // ConnectionLogEvent, LogValue (redacting)
│   ├── ConnectionEngineSystem/           // NetworkExtension + Network adapters
│   │   ├── SystemTunnelController.swift  // actor owning the NE managers
│   │   └── PathNetworkMonitor.swift
│   ├── TunnelIPC/                        // app ↔ extension contract: attempt id, provider failure,
│   │                                     // disconnect reason; used by the engine AND both extensions
│   └── ConnectionEngineTesting/          // fakes: FakeTunnel (scriptable statuses), FakeNetwork,
│                                         // FakeCatalog, TestClock, SeededRandom, LogRecorder
└── Tests/
    ├── ConnectionEngineTests/            // policies (pure) + machine + scenarios
    └── TunnelIPCTests/
```

Products: `ConnectionEngine`, `ConnectionEngineSystem`, `TunnelIPC`, `ConnectionEngineTesting`.

What stays in the app: the port implementations over WSNet, the database/preferences, FileLogger and
the keychain; the composition root that builds the engine; the `VPNConnecting` implementation that
wraps the engine for features (ND-009); and the mapping from `ConnectionEvent` to `TextsAsset` copy and
presentation (ND-014).

---

## 9. Build plan

Each phase ends with something that can be merged and verified. The work targets `neo-5.0`: it needs
the iOS 18 floor and must not destabilise `main` (ND-001).

### Phase 0: spec and decisions (no code)

- Turn `VPN_CONNECTION.md` into a numbered behaviour list (`B-01 …`). Each item becomes a test name.
- Decide [§10](#10-behaviour-changes-to-decide) and the questions in [§12](#12-input-needed).
  Record them in `DECISIONS.md` (proposed ND-022: connection engine package).
- Write `docs/neo/plans/M<N>-connection-engine.md` from this file and post the test plan on the issue.

**Exit:** behaviour list and decisions agreed.

### Phase 1: package skeleton

- `Package.swift`, the four products, Swift 6 mode, and SwiftLint rules for the package (no `import
  Combine`/`UIKit`/`SwiftUI`/`Swinject`, no `DispatchSemaphore`, no `.sync`, no `Thread.sleep`).
- Add it to the Xcode project as a local package, linked into the iOS and tvOS apps (unused).
- CI: `xcodebuild test` for the package scheme on the simulator, with Thread Sanitizer on.

**Exit:** green CI with empty tests; app builds unchanged.

### Phase 2: models and pure policies

- Models, failure taxonomy, `LogValue` redaction.
- Policies, each with tests written against the current behaviour (characterization):
  - `ProtocolPlanner`: moved from #1261;
  - `ServerSelector`: weights, drained servers, forced, pinned, failed exclusion, no server left;
  - `AccessPolicy`: privacy, out of data, banned, Pro, custom credentials, offline;
  - `HydraPolicy`;
  - `FailureClassifier` and `RecoveryPolicy`: the behaviour doc's §10–§11 tables, as parameterized tests;
  - `TunnelSettingsPolicy`: kill switch, LAN, private-address and iOS-version rules;
  - `AutoConnectRules`;
  - `OpenVPNTemplate`: golden-file tests against today's output;
  - `WireGuardConfig`.

**Exit:** every rule in the behaviour list that doesn't need time or I/O has a passing test.

### Phase 3: engine core with fakes

- `ConnectionMachine` with tests for all its transitions, including stale generations.
- The `ConnectionEngine` actor, `AttemptRunner`, `withDeadline`, broadcasters.
- **Scenario tests** using `TestClock` and `FakeTunnel`, one per row of the behaviour doc §10, for
  example:
  - "times out → retries another server → succeeds";
  - "no internet through the tunnel twice → failover offered → countdown → connects with IKEv2";
  - "user taps disconnect during preparation → cancelled, profiles disabled";
  - "OS connects on its own → `.connected(origin: .system)`";
  - "foreground with a dead tunnel → repaired";
  - "hydra fail-closed".
  Each scenario also asserts on the log events.
- The blocked-actor and reentrancy tests from §6.

**Exit:** the full behaviour list passes against fakes; Thread Sanitizer is clean.

### Phase 4: system adapters

- `SystemTunnelController`: profile rendering for IKEv2, OpenVPN and WireGuard; apply, start and stop;
  a status stream from `NEVPNStatusDidChange` (as an async sequence) mapped to a kind; the last stop
  error; the auto-connect rules.
- `PathNetworkMonitor`.
- `TunnelIPC` adopted by both extensions: the attempt id for OpenVPN, the unified failure file and the
  disconnect reason.
- Device tests with the dead-tunnel router setup used for #1249.

**Exit:** a debug-only screen on device connects and disconnects with every protocol through the
engine.

### Phase 5: app adapters and the switch-over seam

- Implement the host ports over WSNet, the server list store, preferences, the keychain and
  FileLogger.
- Implement `VPNConnecting` over the engine (replacing `ConnectionRepository`/`ConnectionOrchestrator`
  behind the same seam, ND-009).
- **Runtime switch:** legacy engine vs new engine, chosen at launch from an internal setting. Default
  is legacy in production and new in internal builds. Profiles are compatible both ways (same bundle
  ids and username tags), so switching never strands a user.
- Move the entry points one at a time: connect button and location → failover popup → network
  change and server drain → foreground reconcile → emergency → Shortcuts/widget (per the decision in
  §12).

**Exit:** internal TestFlight runs the new engine; the device test matrix passes on both engines.

### Phase 6: rollout and removal

- Dogfood. Compare logs from both engines for the same scenarios.
- Make the new engine the default. Keep legacy behind the switch for one release.
- Delete `VPNManager*`, `ConfigurationsManager*`, `VPNStateRepository`, the orchestrator and the
  Combine adapters, and update `VPN_CONNECTION.md` and `AGENTS.md`.

**Exit:** one connection implementation left.

---

## 10. Behaviour changes to decide

Today's behaviour has a few gaps (`VPN_CONNECTION.md` §17). The engine shouldn't copy them by
accident, so each needs a decision before Phase 2:

| Today | Proposal |
| --- | --- |
| The foreground repair bypasses the normal connect: no "connecting" state, no failover, failures only logged | Run it as a `.foregroundRepair` trigger through the same pipeline. It shows Connecting. Whether it may switch protocol is to decide |
| An in-tunnel health check failure records the reason but leaves the tunnel running | The extension stops the tunnel (`cancelTunnelWithError`) after writing the reason. The engine maps it to logout or upgrade |
| The "auth failure → refresh credentials → retry" path never runs (nothing produces it) | Either drop it, or produce it from the OpenVPN/IKEv2 auth errors and keep the single retry |
| Shortcuts/widget restart the last profile as is: no new server, no failover | Keep it (it runs in another process). Optionally, the engine can then repair it on the next foreground |
| The WireGuard key-limit prompt is raised from deep inside config building | The connect returns `.needsUser(.confirmKeyReplacement)`; the host asks the user and calls connect again with `.replaceOldestWireGuardKey` |
| Waiting for a tunnel is a 0.5 s poll; profile switching uses fixed 1–2 s sleeps | Event-driven waits with deadlines; any remaining delay is a named constant with a measured reason |
| Retries share an attempt id with no try number; unclassified failures log only a type name | Fixed by the logging contract (§7) |

---

## 11. Risks

- **The connect path is safety-critical and releases are infrequent.** Mitigations: the runtime
  switch, profile compatibility, the scenario suite, device tests, and one release with both engines.
- **System quirks that only show on devices:** the first-profile `configurationInvalid` race, stale
  manager instances after a WireGuard save, kill switch blocking the API. Each becomes a named
  behaviour with a fake scenario *and* a device check.
- **Reentrancy bugs in the actor.** Mitigated by attempt generations, the pure state machine, and
  tests that interleave commands at every `await` point (`TestClock` + suspension points in fakes).
- **Scope creep into the extensions.** Only `TunnelIPC` is shared in this plan.
- **White-label needs that are still unknown**, which could reshape the configuration surface.

---

## 12. Input needed

Answers to these change the plan. Recommendations are in brackets.

1. **Where it lives:** an in-repo local package, or its own repository? [in-repo first, split later if
   another app consumes it]
2. **Branch and floor:** `neo-5.0` only, with iOS/tvOS 18 for `Mutex`? [yes]
3. **Tracking:** is #1259 the right issue, or should this be a new epic under #1116? (I couldn't reach
   GitLab from here to check.)
4. **[§10](#10-behaviour-changes-to-decide) decisions**, especially whether foreground repair may
   switch protocol, and whether the extension should stop the tunnel on a failed health check.
5. **Failover ownership:** should the engine own the 10 s countdown and emit `protocolSwitchOffered`,
   leaving the UI to render and answer it? [yes, it's policy]
6. **Shortcuts/widget:** keep "restart the last profile", or run a light engine in the intent process?
   [keep, and reconcile on foreground]
7. **White-label scope:** which brands, and which knobs they need beyond §3 (protocol set, default
   order, DNS, timeouts, hydra on/off, emergency connect on/off).
8. **tvOS:** confirm the differences: no kill switch or LAN, no Wi-Fi name, so no per-network rules?
9. **Tunnel extensions:** should a later phase move the provider code into the package as well (a
   `TunnelKit` product)?
10. **Rollout:** how should the runtime switch be controlled? Internal setting only, or also a remote
    flag? Note the rule against adding backend collection: a flag is fine, metrics are not.
