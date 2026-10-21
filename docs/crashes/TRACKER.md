# Crash tracker

The long-lived record of every crash signature we have triaged. Goal: zero crashes.
How to run the weekly pass is in [README.md](README.md); the latest generated numbers are in [LATEST.md](LATEST.md).

`scripts/crashes.py report` reads the signature tables below, so keep their shape:
one row per Apple signature id, grouped under a `###` family heading.

| Column | Meaning |
| --- | --- |
| Signature | Apple's crash point id from Organizer. Stable across versions. |
| Status | `open` · `investigating` · `fix-merged` (on `main`, not shipped) · `fixed` (shipped in *Fixed in*) · `verified` (gone in the fixed build with enough sessions) · `external` (not our code, e.g. jailbreak tweaks) |
| Fixed in | First App Store build that carries the fix, as `3.15.1 (5420)`, or just `3.15.1` for every build of it. Required for `fixed`; the report flags any crash in that build or later as *still crashing after fix*. |

Families started from [#1142](https://gitlab.int.windscribe.com/ws/client/iosapp/-/work_items/1142), which holds the evidence history for A–E. Signatures were matched to those families by crash point and process; confirm against the logs when a family is next worked on.

## iOS

### A. Logger file-write exception

FileHandle seek/write/close raising Objective-C exceptions on the logger's append path. !1562 replaced the logger storage; !1616 replaced the exception-raising calls. Both merged to `main` 2026-10-01, after the 3.14.2 cut.

3.15.1 (5420) ships !1562 (cherry-picked as `afdeeb84`) but **not !1616**. The `FileLoggerImpl` functions below no longer exist in that build, so these exact signatures should stop. The same `seekToEndOfFile()` / `write(_:)` / `closeFile()` calls now live in `FileLogSegmentStore` (lines 147–149), so expect a new signature there until !1616 ships. Add it to this family when it appears.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `J9cuDaCmIEsnKwzn10xng` | App | `FileLoggerImpl.flushLogBuffer(completion:)` (FileLoggerImpl.swift:265) | fixed | 3.15.1 (5420) | !1562 (code removed); !1616 not shipped |
| `BenjicgTYFG2PBYrFOcqJX` | WireGuardTunnel | `FileLoggerImpl.writeLogsToFile(_:)` (FileLoggerImpl.swift:304) | fixed | 3.15.1 (5420) | !1562 (code removed); !1616 not shipped |
| `Ccb_V6YX1MQPWgendwVXfd` | PacketTunnel | `FileLoggerImpl.writeLogsToFile(_:)` (FileLoggerImpl.swift:307) | fixed | 3.15.1 (5420) | !1562 (code removed); !1616 not shipped |

### B. Realm migration invalid property

`LocalDatabaseImpl.migrate()` wrote `showServerHealth`, which the destination `UserPreferences` schema does not have.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `CeTBM4rZiETYHs4CfwSHlI` | App | `+[RLMRealm realmWithConfiguration:confinedTo:error:]` migration block (RLMRealm.mm:474) | fix-merged | | !1617; not in 3.15.1 (5420) |

### C. PacketTunnel run-loop SIGABRT

Main thread idle in `mach_msg2_trap` under PlugInKit/NSExtensionMain with no app-owned abort frame. Who requests the abort is still unknown; !1557 shipped in 3.14.x and did not remove it. No new fix in 3.15.1.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `DCf2XM42vUcB-tzmFnSFKs` | PacketTunnel | `-[PKService runUsingServiceListener:]` + 364 (PKService.m:219) | investigating | | |
| `CZBQ2IdFRxBF6SnHifToRn` | PacketTunnel | `-[PKService runUsingServiceListener:]` + 380 | investigating | | Same family as above until evidence splits them |

### D. PacketTunnel Go-wait SIGABRT

Triggered thread waiting in the Go runtime while another thread runs `runtime.exit_trampoline` → `exit` → native destructors. May share C's process-exit cause; kept separate until shown.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `CiaUlfGIG4IOtyBXHSh8Ck` | PacketTunnel | `runtime.pthread_cond_wait_trampoline.abi0` (sys_darwin_arm64.s:433) | investigating | | |

### E. UIKit list-trait assertion

`_assertionFailure` in `UITraitCollection.CoreListMetricsEnvironment.userInterfaceIdiom` while a UITableView updates list metrics during a navigation transition. Originating screen not yet identified.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `D-Da8l-fOTBnP4Zg1cj1ay` | App | `UITraitCollection.CoreListMetricsEnvironment.userInterfaceIdiom.getter` | open | | |

### X. External / out of scope

Crashes caused by code we do not ship. Tracked so the report stops flagging them.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `Cp1938x3_mpoGNuQDeypCc` | WireGuardTunnel | DYLD: `CydiaSubstrate.framework` not loaded | external | | Jailbreak tweak injected into the extension; see #1142 |

## tvOS

No families yet.
