# Test plan: connection engine parity

**Goal:** prove that the connection engine ([plan](VPN_CONNECTION_ENGINE_PLAN.md)) **loses no ability**
and **behaves the same** as today's connection ([behaviour doc](VPN_CONNECTION.md)). The only
exceptions are the changes we agree in the plan's §10. Any other difference is a bug until someone
decides otherwise.

This file is the long-lived plan for the whole migration. Each phase's MR posts its own results
against the IDs below, in the results format from `docs/testing/TEST_PLAN_TEMPLATE.md`.

---

## Contents

1. [How parity is proven](#1-how-parity-is-proven)
2. [Environment](#2-environment)
3. [Behaviour inventory (the checklist)](#3-behaviour-inventory-the-checklist)
4. [Intended differences](#4-intended-differences)
5. [Device scenarios](#5-device-scenarios)
6. [Neighbour checks](#6-neighbour-checks)
7. [Non-functional checks](#7-non-functional-checks)
8. [Log parity](#8-log-parity)
9. [Exit criteria per phase](#9-exit-criteria-per-phase)
10. [Not covered, and why](#10-not-covered-and-why)
11. [Tooling to build](#11-tooling-to-build)
12. [Results format](#12-results-format)

---

## 1. How parity is proven

**Same inputs, same observable outputs**, checked in four layers. Every behaviour in §3 is covered by
at least one automated layer, and by a device run whenever it involves a real tunnel.

| Layer | What it proves | How |
| --- | --- | --- |
| **R: rule fixtures** | Each pure rule gives the same answer as legacy | **Characterization tests** are written against the legacy code first, in `WindscribeTests` on `neo-5.0`. Their inputs and outputs are saved as **shared fixtures** (JSON and golden files). The engine's policy tests then run the **same fixtures**. A fixture can't be edited to make the engine pass; changing one needs an intended-difference entry (§4). |
| **S: scenarios** | The engine's behaviour over time: states, retries, failover, prompts, logs | Engine tests with fakes and `TestClock`, one per scenario in §3. Each asserts on (a) the state sequence, (b) the events, (c) the port calls (which tunnel started, which server), and (d) the log events. |
| **D: device differential** | Real tunnels and system quirks behave the same | The device scenarios in §5 are run on **the legacy engine and the new engine in the same build** (runtime switch, plan Phase 5). Both logs are reduced to a **behaviour trace** (§11), and the two traces are compared. |
| **B: baseline** | We know what "the same" looked like before any change | The §5 device matrix is run **once on the legacy build before Phase 2 starts**. The traces and recordings are kept as the reference. |

The rule fixtures are the parity proof for logic. The device differential is the parity proof for
anything that touches the system. The scenarios keep the engine from regressing between device runs.

---

## 2. Environment

- **Simulator** (iOS and tvOS): layers R and S, the app adapters, and the UI mapping of events.
- **Device** (asked for before each run): layers D and B. iPhone on the latest iOS, plus one device on
  the lowest supported iOS (18). Apple TV for the tvOS rows.
- **Build:** `Windscribe-Debug` (production API), with the engine switch in internal settings.
  Staging only for the purchase-related neighbour checks.
- **Accounts** (Keychain labels, never credentials): `free-prod`, `pro-prod`. Labels still to add
  in `docs/testing/README.md`:
  - `out-of-data-prod`
  - `wg-key-limit-prod` (an account at its WireGuard key limit)
  - a test account whose session can be invalidated by logging out of all devices (process to confirm)
- **Network setups:**
  - normal Wi-Fi;
  - cellular;
  - airplane mode;
  - the GL.iNet test router (dead-tunnel recipe and API-unreachable recipe from #1249/#1183, plus a
    new **per-protocol block** recipe: reject one protocol's port so it fails and failover runs);
  - a Wi-Fi whose address is outside the private ranges (or a router set up that way), for the kill
    switch/LAN rules.
- **A hydra profile** pointing at a reachable entry and at an unreachable one.

---

## 3. Behaviour inventory (the checklist)

This is the list of abilities and behaviours to keep. Each row needs evidence in every layer that's
marked. ✔ = required, ○ = optional, — = not applicable.

### Connect (C)

| ID | Behaviour | R | S | D |
| --- | --- | --- | --- | --- |
| B-C01 | Connect goes Disconnected → Connecting → Testing → Connected; the UI shows Connected only after the test | — | ✔ | ✔ |
| B-C02 | Privacy not accepted → privacy prompt, no tunnel; connects by itself once accepted | ✔ | ✔ | — |
| B-C03 | Out of data → upgrade prompt, no tunnel | ✔ | ✔ | ○ |
| B-C04 | Banned → no tunnel and no prompt from the connect | ✔ | ✔ | — |
| B-C05 | Free user + Pro location without access → upgrade prompt | ✔ | ✔ | ✔ |
| B-C06 | Custom config needing credentials → edit-config prompt; a missing config → nothing | ✔ | ✔ | — |
| B-C07 | Offline (and not already on a VPN) → no-internet alert, no tunnel | ✔ | ✔ | ✔ |
| B-C08 | Kill switch on → the current tunnel is torn down before preparing | — | ✔ | ✔ |
| B-C09 | Other protocols' profiles are stopped and lose auto-connect before the new one starts | — | ✔ | ✔ |
| B-C10 | The new profile is saved enabled, with auto-connect on and the current network rules | ✔ | ✔ | ✔ |
| B-C11 | Tunnel start deadline: 20 s for WireGuard/IKEv2, 30 s for OpenVPN | ✔ | ✔ | ○ |
| B-C12 | Preparation deadline 30 s; when it fails with a tunnel up, that tunnel is dropped and preparation retried once | — | ✔ | ✔ |
| B-C13 | Pinned IP is pinned after the test; a pin failure keeps Connected and shows an alert | — | ✔ | ✔ |
| B-C14 | Success: remembers the protocol, clears failed servers, counts the connection; push prompt on the 2nd, Siri on the 5th, review every 3rd | ✔ | ✔ | ○ |
| B-C15 | A new connect cancels the running one; disconnect cancels a running connect; a cancelled attempt leaves its profile disabled | — | ✔ | ✔ |
| B-C16 | The UI stays "Connecting" through internal teardown and retries (no flicker to Disconnected) | — | ✔ | ✔ |
| B-C17 | Emergency connect: no access checks, no kill switch, LAN allowed, connect-always rule, no test or pin | ✔ | ✔ | ✔ |
| B-C18 | Custom config: protocol from the file (`.conf` first, then `.ovpn`); unsaved credentials are cleared after use | ✔ | ✔ | ✔ |
| B-C19 | Static IP: random node of the static IP, its own credentials, never hydra-fronted | ✔ | ✔ | ✔ |
| B-C20 | IKEv2's first-save `configurationInvalid` → wait 2 s and retry | — | ✔ | ○ |
| B-C21 | Every protocol connects: WireGuard, IKEv2, UDP, TCP, Stealth, WStunnel, each on a non-default port too | — | ✔ | ✔ |

### Protocol choice (P)

| ID | Behaviour | R | S | D |
| --- | --- | --- | --- | --- |
| B-P01 | Default order from the port map; without one: WireGuard 443, IKEv2 500, UDP, TCP, Stealth, WStunnel 443 | ✔ | — | — |
| B-P02 | Priority (last wins): good → Manual → network preferred → one-off pick → custom config; failed go last | ✔ | ✔ | — |
| B-P03 | The protocol that last worked is forgotten after 12 h and when the network type changes | ✔ | ✔ | — |
| B-P04 | Disconnect resets the list; changing mode, protocol or port refreshes the list without reconnecting | ✔ | ✔ | ○ |
| B-P05 | The UI shows the next-up protocol when disconnected and the running one when connected | — | ✔ | ✔ |
| B-P06 | Hydra: Auto → WireGuard on the default port; Manual non-WireGuard → refused with an alert | ✔ | ✔ | ✔ |

### Server choice (S)

| ID | Behaviour | R | S | D |
| --- | --- | --- | --- | --- |
| B-S01 | Drained servers are never picked | ✔ | ✔ | — |
| B-S02 | A forced server wins | ✔ | — | ○ |
| B-S03 | A pinned server is used unless pinning is ignored for this connect | ✔ | ✔ | ✔ |
| B-S04 | Weighted random (seeded fixtures give the same pick as legacy); plain random when the weights are 0 | ✔ | — | — |
| B-S05 | Failed servers are skipped; that list is cleared on success, location change and protocol change | ✔ | ✔ | — |
| B-S06 | No server left → protocol failover | ✔ | ✔ | — |
| B-S07 | Location no longer usable → sibling datacenter, else best location; hydra locations never fall back | ✔ | ✔ | — |

### Failures and recovery (F)

| ID | Behaviour | R | S | D |
| --- | --- | --- | --- | --- |
| B-F01 | Timeout → server marked failed → one retry on another server (user connects, not custom) → failover | ✔ | ✔ | ✔ |
| B-F02 | No internet through the tunnel → same as B-F01 | ✔ | ✔ | ✔ |
| B-F03 | WireGuard registration/config failure → one retry with a forced refresh → failover | ✔ | ✔ | ○ |
| B-F04 | WireGuard key limit → user asked; accept → oldest key replaced and connects; decline → stays disconnected, nothing shown | — | ✔ | ✔ |
| B-F05 | Session invalid → logout | ✔ | ✔ | ✔ |
| B-F06 | Account limitation (expired, Free↔Pro changed) → upgrade prompt | ✔ | ✔ | ○ |
| B-F07 | Network unavailable during connect → no-internet alert | ✔ | ✔ | ✔ |
| B-F08 | Tunnel errors (DNS, backend start, bad saved config) → failover | ✔ | ✔ | ○ |
| B-F09 | Custom config failing its test → auth-failure alert, no failover | ✔ | ✔ | ✔ |
| B-F10 | Hydra entry unreachable after retries → hydra alert, stays disconnected, no failover | ✔ | ✔ | ✔ |
| B-F11 | Failover on a network with a preferred protocol → no popup | ✔ | ✔ | ○ |
| B-F12 | Failover in Manual mode → "switch to Auto" prompt | ✔ | ✔ | ✔ |
| B-F13 | Failover without internet → no-internet alert instead of the countdown | ✔ | ✔ | ✔ |
| B-F14 | Popup with a 10 s countdown → connects with the next protocol (trigger failover); picking connects now; cancel disconnects when not connected | — | ✔ | ✔ |
| B-F15 | Every protocol failed → "all protocols failed" screen, list reset | ✔ | ✔ | ✔ |
| B-F16 | A connect started by the user stops a running countdown | — | ✔ | ○ |
| B-F17 | After a failover success on a known network → "save as preferred?" offer | ✔ | ✔ | ✔ |
| B-F18 | Errors that need the user never trigger failover; errors that do never show an extra prompt | ✔ | ✔ | — |

### While connected (W)

| ID | Behaviour | R | S | D |
| --- | --- | --- | --- | --- |
| B-W01 | Network change: reconnect only when the new network's preferred protocol differs | ✔ | ✔ | ✔ |
| B-W02 | Joining a network with auto-secure off → disconnected (by the app in the foreground, by the OS otherwise) | — | ✔ | ✔ |
| B-W03 | Server drained → reconnect in the same location; downgraded account on a Pro location → disconnect | ✔ | ✔ | ○ |
| B-W04 | Out of data / banned / push "expired" → disconnect (custom configs are kept on out of data) | ✔ | ✔ | ○ |
| B-W05 | In-tunnel health check finds invalid session / changed account → logout / reset + session refresh on the next disconnect or foreground | ✔ | ✔ | ✔ |
| B-W06 | Foreground while connected → tunnel test; dead → repaired on another server with the same protocol; invalid location → disconnect | — | ✔ | ✔ |
| B-W07 | Foreground while disconnected with kill switch still on → kill switch turned off | — | ✔ | ✔ |
| B-W08 | Cold launch: waits up to 5 s for the tunnel state, then runs only the test | — | ✔ | ✔ |
| B-W09 | A test that fails after the user changed the connection does nothing | — | ✔ | ✔ |
| B-W10 | Going to background cancels a running test | — | ✔ | ✔ |
| B-W11 | Tunnel stopped by an app update → profiles reset on the next launch | — | ✔ | ○ |
| B-W12 | Location picked while connected → reconnect (same protocol too); while connecting → "still connecting" alert | ✔ | ✔ | ✔ |

### Outside the app (O)

| ID | Behaviour | R | S | D |
| --- | --- | --- | --- | --- |
| B-O01 | Auto-connect rules: disconnect on auto-secure-off Wi-Fi names and on Cellular when it's off; connect everywhere else | ✔ | — | ✔ |
| B-O02 | One-time connect on an auto-secure-off network; the override clears on connect and on disconnect | ✔ | ✔ | ✔ |
| B-O03 | Disconnect turns off auto-connect and kill switch; the OS doesn't reconnect | — | ✔ | ✔ |
| B-O04 | An OS-started WireGuard tunnel uses the latest keys/server and the hydra front | — | — | ✔ |
| B-O05 | Shortcuts/widget connect and disconnect the last profile and reply success / failure / timeout | — | — | ✔ |
| B-O06 | Siri activity, URL and home-screen shortcut connect/disconnect | — | ○ | ✔ |
| B-O07 | Logout removes every VPN profile, including ones not loaded yet | — | ✔ | ✔ |
| B-O08 | A connection started outside the app shows as Connected (no Testing) and the IP refreshes | — | ✔ | ✔ |
| B-O09 | Changing a network's auto-secure setting rewrites the rules on every installed profile | ✔ | ✔ | ✔ |

### Tunnel settings and display (T)

| ID | Behaviour | R | S | D |
| --- | --- | --- | --- | --- |
| B-T01 | Kill switch / LAN / private-address / iOS-version matrix → `includeAllNetworks` / `excludeLocalNetworks` | ✔ | — | ✔ |
| B-T02 | IKEv2 server identity choice (hostname vs IP) by kill switch and LAN | ✔ | — | ○ |
| B-T03 | Custom DNS applied in both tunnel types | — | — | ✔ |
| B-T04 | OpenVPN template patching, anti-censorship lines, Stealth/WStunnel proxy lines (golden files) | ✔ | — | ✔ |
| B-T05 | The status shows the real protocol and port: Stealth/WStunnel detected, hydra shows the requested port, IKEv2 shows 500 | ✔ | ✔ | ✔ |
| B-T06 | tvOS: same flow, no kill switch or LAN settings | ✔ | ✔ | ✔ |

### Logging (L)

| ID | Behaviour | R | S | D |
| --- | --- | --- | --- | --- |
| B-L01 | Every command has `attempt.start` and `attempt.end` with one attempt id and the try count | — | ✔ | ✔ |
| B-L02 | Every failure logs reason + stage + evidence, captured before teardown | — | ✔ | ✔ |
| B-L03 | Every decision is logged with its reason (protocol, server, retry, failover, stop) | — | ✔ | ✔ |
| B-L04 | What the user was shown is logged | — | ✔ | ✔ |
| B-L05 | Both extensions log `provider.*` lines with the same attempt id (IKEv2: by time) | — | — | ✔ |
| B-L06 | No keys, credentials, auth hashes or configs; IPs and hosts redacted | ✔ | ✔ | ✔ |
| B-L07 | Nothing the engine needs for diagnosis is debug-level (it all survives release builds) | ✔ | ✔ | ✔ |

---

## 4. Intended differences

These are the only places where the engine may behave differently from the baseline. Each one needs a
decision in `DECISIONS.md` first, and then a test that asserts the **new** behaviour. The rest of §3
must match the baseline.

| ID | Change (plan §10) | Status | Replaces |
| --- | --- | --- | --- |
| X-01 | The foreground repair runs through the normal pipeline: shows Connecting, has a retry, maybe failover | to decide | part of B-W06 |
| X-02 | A failed in-tunnel health check stops the tunnel | to decide | part of B-W05 |
| X-03 | The auth-failure refresh + retry: dropped, or produced from real auth errors | to decide | — |
| X-04 | Key-limit question returned as `needsUser` and answered by a new connect | to decide | the B-F04 mechanism (what the user sees stays the same) |
| X-05 | Event-driven waits instead of polling and fixed sleeps | to decide | timing only; B-C11 deadlines unchanged |
| X-06 | New logging contract | to decide | adds to B-L*; §8 keeps the old tags readable |

---

## 5. Device scenarios

Each one runs **on the baseline (B)** and **on both engines through the switch (D)**. The traces are
compared (§11). Evidence per run: a screen recording, the exported log, and the trace diff.

| # | Setup / how it's forced | Steps | Expected (= baseline) | IDs |
| --- | --- | --- | --- | --- |
| D1 | `pro-prod`, Wi-Fi, Auto | Connect with each protocol in turn (Change Protocol) | Connected each time, the correct protocol/port shown, IP changes | B-C01, B-C21, B-T05 |
| D2 | Kill switch on, LAN off, then LAN on; non-private Wi-Fi as well | Connect, check local network access, disconnect | Matches the B-T01 matrix; internet works after disconnect | B-C08, B-T01, B-O03 |
| D3 | Router: dead-tunnel recipe after connecting | Background, then foreground the app | Repaired on another server, same protocol (or X-01) | B-W06, B-F02 |
| D4 | Router: dead tunnel, then kill the app and relaunch | Cold launch | Waits for state, tests, repairs | B-W08 |
| D5 | Router: block the WireGuard port only | Connect in Auto | One retry, popup, 10 s countdown, connects on IKEv2, offers "save as preferred" | B-F01, B-F14, B-F17 |
| D6 | Same as D5, in Manual mode | Connect | "Switch to Auto" prompt | B-F12 |
| D7 | Router: block every protocol's port | Connect, let each countdown run | "All protocols failed" | B-F15 |
| D8 | Router: API-unreachable recipe while connected | Change location | Old tunnel dropped, preparation retried, connects | B-C12 |
| D9 | Airplane mode | Connect | No-internet alert | B-C07 |
| D10 | Mark the current Wi-Fi auto-secure off | While connected; then connect manually (one-time); then lock and unlock | Disconnects; the one-time connect stays up; the OS rules hold | B-W02, B-O01, B-O02 |
| D11 | Two Wi-Fi networks, one with a preferred protocol | Move between them while connected | Reconnects only on the preferred-protocol network | B-W01 |
| D12 | `free-prod` | Pick a Pro location | Upgrade prompt, no tunnel | B-C05 |
| D13 | `wg-key-limit-prod` | Connect WireGuard; decline; connect again and accept | Decline: stays disconnected; accept: connects | B-F04 |
| D14 | Session invalidated from another device while connected | Wait for the health check (wake / handshake retry), then foreground | Logout (and the tunnel stops if X-02) | B-W05, B-F05 |
| D15 | Hydra profile, reachable entry, then unreachable entry | Connect in Auto; then Manual with UDP | Connects via the entry; unreachable → hydra alert; Manual UDP → "needs WireGuard" | B-P06, B-F10 |
| D16 | Custom WireGuard config and custom OpenVPN config (one with credentials not saved) | Connect each | Connects; unsaved credentials gone afterwards | B-C18 |
| D17 | Static IP | Connect with WireGuard and OpenVPN | Connects to a node of that static IP | B-C19 |
| D18 | Emergency connect from the login screen (API blocked by the router) | Use emergency connect, then log in | Connects; login works through it; disconnect cleans up | B-C17 |
| D19 | Connect, then Shortcuts "Disconnect"/"Connect", and the widget | — | Replies match; the app shows the right state on foreground | B-O05, B-O08 |
| D20 | Tap connect, then disconnect within 1 s; then connect A and tap location B mid-connect | — | Ends disconnected / "still connecting" alert; no stray profiles enabled | B-C15, B-W12 |
| D21 | Pin an IP on a location, connect; then pin an IP that fails | — | Pinned IP shown; failure → still connected + alert | B-C13 |
| D22 | Logout while connected | — | Tunnel stops, Settings ▸ VPN shows no Windscribe profiles | B-O07 |
| D23 | Custom DNS + anti-censorship on, Stealth and WStunnel | Connect, check DNS and the extension log | DNS applied; proxy started with the right type | B-T03, B-T04 |
| D24 | tvOS: connect, change location, failover (router), disconnect | — | Same as iOS, minus kill switch/LAN | B-T06 |
| D25 | iOS 18 device: D1, D2, D5 | — | Same as on latest iOS | B-T01, B-C21 |

---

## 6. Neighbour checks

From `IMPACT_MAP.md` (the "VPN connect, disconnect and status", "Network changes", "App lifecycle" and
"What the extensions share" chains):

| # | Why (chain) | Check | Runs on |
| --- | --- | --- | --- |
| N1 | Status → widget data and reload | The widget shows the right city/state after connect, disconnect and failover | device |
| N2 | Status → latency (full ping on disconnect, cancel on connect) | Latency values refresh after disconnect; no ping while connected | device |
| N3 | Status → IP shown | IP changes on connect and returns on disconnect; on-demand connect refreshes it | device |
| N4 | Connect → bridge API / node id | The bridge-IP menu and IP pinning work after connect | device |
| N5 | Connection count → prompts | Push, Siri and review prompts at 2 / 5 / every 3rd connect | simulator (fake engine) + device |
| N6 | Session hub → WireGuard keys deleted on Free↔Pro | After an upgrade/downgrade, the next WireGuard connect re-registers and works | device |
| N7 | Server list refresh (every 60 s) → drain check | A connected tunnel isn't dropped by a refresh that doesn't drain its server | device (long run) |
| N8 | Network rules screen → auto-connect rules on every profile | Toggling a network rewrites the rules (B-O09) | device |
| N9 | Login / logout → profiles, user scope reset | Logout → login → connect in the same launch | device |
| N10 | Extensions ↔ app group (keys, reasons, app-update flag) | Both extensions still read and write their keys (D14, B-W11) | device |
| N11 | Neo `VPNConnecting` consumers (Home, auth screens, Preferences) | Home connect button, location cards and state animations follow the engine's state | simulator + device |
| N12 | Logs export | The exported log contains the engine and extension lines (§8) | device |

---

## 7. Non-functional checks

| # | Check | Pass condition |
| --- | --- | --- |
| NF1 | **Time to connected**: 10 connects per protocol on each engine, same device and network | Engine p50 ≤ legacy p50, and p90 no more than 10 % worse |
| NF2 | **Time to failover popup** (D5) | ≤ legacy |
| NF3 | **Main-thread hangs** during connect/disconnect/failover (signposts + Instruments Hangs) | No hang > 100 ms attributable to the engine; no engine call on the main thread > 1 ms |
| NF4 | **Blocked actor**: a fake port that never returns | `state`, `events()`, `disconnect()` respond within 10 ms of test-clock time |
| NF5 | **Reentrancy**: interleave connect/disconnect/location change at every suspension point (S layer) | No stale attempt changes the state; no profile left enabled after a disconnect |
| NF6 | **Thread Sanitizer** on the package tests and an app run of D1/D20 | Clean |
| NF7 | **Memory**: 50 connect/disconnect cycles | No growth in engine objects (Instruments Allocations); streams released when subscribers go away |
| NF8 | **Swift 6**: package builds in Swift 6 mode | No warnings; no `@unchecked Sendable` without a comment |
| NF9 | **Profile compatibility**: switch engines in both directions with a profile installed and connected | No duplicate profiles, no lost connection after relaunch |

---

## 8. Log parity

- **Contract tests (S):** each scenario asserts on its log events (B-L01–B-L04, B-L06, B-L07).
- **Device (D):**
  - every device run's log is checked for the full stage chain of each attempt, and for the
    extension's `provider.*` lines with the same id (B-L05);
  - a **redaction scan** (§11) runs on every exported log and fails on keys, auth hashes or
    unredacted IPs.
- **Support readability:** a table in `VPN_CONNECTION.md` §16 maps the old tags (`VPNConfiguration`,
  `ConnectionViewModel`, `ProtocolManager`…) to the new stages. Whoever reads logs from both versions
  during rollout should be able to answer the same six questions from either one.

---

## 9. Exit criteria per phase

| Plan phase | Must pass before merging |
| --- | --- |
| 0: spec | §3 agreed; §4 decided; **baseline (B) run done and stored**; accounts and router recipes ready |
| 1: skeleton | Package CI green with TSan; app builds unchanged on iOS and tvOS |
| 2: rules | Every R-marked row passes on the **shared legacy fixtures** |
| 3: engine core | Every S-marked row passes; NF4, NF5, NF6, NF8 |
| 4: system adapters | D1, D2, D20, D22, D23 on the engine through a debug screen |
| 5: app adapters + switch | Every D-marked row on both engines with clean trace diffs (or a §4 entry); §6; NF1–NF3, NF7, NF9 |
| 6: default on | One internal TestFlight cycle on the engine with no parity bug open; the device matrix re-run on the release candidate |
| 6: legacy removed | The full device matrix once more on the build without legacy; §3 checklist signed off |

---

## 10. Not covered, and why

- **Every iOS version between 18 and the latest:** only the lowest and the latest are run (D25).
- **Real purchases:** only the session effects of a plan change are checked (N6), with existing
  accounts.
- **Carrier-specific cellular behaviour** and captive portals: no setup to force them reliably.
  Covered by dogfooding.
- **Server-side failures** (a node rejecting a WireGuard key, a backend outage) beyond what the router
  can simulate: covered at the S layer with fakes.
- **Long-term memory** of the remembered protocol (12 h expiry) on device: covered at the R and S
  layers with the test clock.

---

## 11. Tooling to build

- **Characterization tests and shared fixtures** (Phase 0–2): tests in `WindscribeTests` on
  `neo-5.0` call the legacy rules (`ProtocolPlanner`, on-demand rules, `applySettings`,
  `editOpenVPNConfig`, server selection with a seeded random, `VPNFailureClassifier`, hydra decisions,
  access checks, connection info parsing) and write fixtures under
  `Packages/ConnectionEngine/Tests/Fixtures/`. The engine's tests read the same files.
- **Behaviour trace extractor** (`scripts/vpn-trace.py`, run with `python3 -I`): reads an exported log
  from either engine and prints a normalized sequence with timestamps removed: user command → UI
  states → protocol/port → server changed (yes/no) → prompts shown → final state. Legacy is mapped
  from today's lines: status lines, the "Protocols to connect List", `ConnectionViewModel` errors and
  the trigger logs. A second mode diffs two traces.
- **Redaction scanner** in the same script: flags anything that looks like a WireGuard key, an auth
  hash, or an unredacted IPv4/IPv6 address.
- **Router recipes** added to the testing docs: dead tunnel, API unreachable, and a new per-protocol
  port block.
- **Engine switch** in internal settings (plan Phase 5), visible in the exported log header.

---

## 12. Results format

Each phase MR posts the rows it covers:

| ID | Layer | Legacy (baseline) | Engine | Diff | Evidence |
| --- | --- | --- | --- | --- | --- |
| B-F01 | D (D5) | pass | pass | none | recording, log, trace diff |

Build tested: `<scheme> <commit>`, engine switch `<legacy/engine>`, on `<device, OS>`. Failed,
blocked or differing rows are listed with what happened. They are never left out.
