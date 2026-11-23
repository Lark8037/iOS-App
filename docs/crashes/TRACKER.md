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

**2026-W44:** that signature arrived. `FileLogSegmentWriter.append` → `-[NSConcreteFileHandle writeData:]` (FileLogSegmentStore.swift:149) throws in both the app and WireGuardTunnel on 3.15.1 (5420). !1616 replaces these calls; ship it to stop this.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `J9cuDaCmIEsnKwzn10xng` | App | `FileLoggerImpl.flushLogBuffer(completion:)` (FileLoggerImpl.swift:265) | fixed | 3.15.1 (5420) | !1562 (code removed); !1616 not shipped |
| `BenjicgTYFG2PBYrFOcqJX` | WireGuardTunnel | `FileLoggerImpl.writeLogsToFile(_:)` (FileLoggerImpl.swift:304) | fixed | 3.15.1 (5420) | !1562 (code removed); !1616 not shipped |
| `Ccb_V6YX1MQPWgendwVXfd` | PacketTunnel | `FileLoggerImpl.writeLogsToFile(_:)` (FileLoggerImpl.swift:307) | fixed | 3.15.1 (5420) | !1562 (code removed); !1616 not shipped |
| `DaKSp1JtCefmSCk9CMPCdV` | HomeWidget | `FileLoggerImpl.writeLogsToFile(_:)` (FileLoggerImpl.swift:304), `-[NSConcreteFileHandle writeData:]` exception | fixed | 3.15.1 (5420) | Same exception in the widget process; triaged 2026-W43 |
| `CkRmKmHIy-sCxUQPW_Unht` | App | `FileLogSegmentWriter.append(_:to:)` (FileLogSegmentStore.swift:149), `writeData:` exception | fix-merged | | New in 3.15.1 (5420); fixed on `main` by !1616, not yet shipped; Triaged 2026-W44. W46: 12 on 3.15.2; !1616 is not in 3.15.2 or 3.15.3, first ships in 3.16.1 |
| `B-E09zkeLgm5qBPcV8DIFb` | WireGuardTunnel | Same in the tunnel's logger | fix-merged | | New in 3.15.1 (5420); !1616 not yet shipped; Triaged 2026-W44. W46: !1616 first ships in 3.16.1 |
| `DEXMrRGeZqGnNDiBbzySam` | PacketTunnel | `FileLogSegmentWriter.append(_:to:)` (FileLogSegmentStore.swift:149), `writeData:` exception | fix-merged | | Same write exception in the OpenVPN/IKEv2 tunnel's logger, 3.15.2 (5921) on iOS 26.6; !1616 first ships in 3.16.1. Triaged 2026-W47 |

### B. Realm migration invalid property

`LocalDatabaseImpl.migrate()` wrote `showServerHealth`, which the destination `UserPreferences` schema does not have.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `CeTBM4rZiETYHs4CfwSHlI` | App | `+[RLMRealm realmWithConfiguration:confinedTo:error:]` migration block (RLMRealm.mm:474) | investigating | | !1617 (in 3.16.1) fixed the `showServerHealth` write. W48: still 1 crash on 3.16.1 (6419), now `RLMDynamicGetByName` reading `oldObject["groupId"]` in the `oldSchemaVersion < 52` `BestLocation` step (LocalDatabaseImpl+Migration.swift:208), reached from `RealmKeychainPortMigration.portSession` at launch. Every `BestLocation` schema in git has `groupId`, so the device's Realm file predates or diverges from them; one log, cause not confirmed |

### C. PacketTunnel run-loop SIGABRT

Main thread idle in `mach_msg2_trap` under PlugInKit/NSExtensionMain with no app-owned abort frame. Who requests the abort is still unknown; !1557 shipped in 3.14.x and did not remove it. No new fix in 3.15.1.

**2026-11-13 (3.16.1 public testing):** two crashes, both `DCf2XM42vUcB-tzmFnSFKs`: 3.16.1 (6258) on iPhone15,3 and 3.16.1 (6347) on iPhone18,4, both iOS 27.3 beta (24C5037i). Same shape as before, so not new in 3.16.1 (3.15.2 had 173 of this signature in the same 14 days). The 6347 log is the first in this family to show who ends the process: thread 2 is in `exit` → `__cxa_finalize_ranges`, called from Go (`runtime.exit_trampoline` ← `crosscall2`), 1.1 s after the extension launched, while the main thread sits idle in the run loop. So Go code in PacketTunnel ends the process (a Go fatal error or an exit call), and the SIGABRT comes from C++ teardown during that exit. That ties this family to D, which has the same `exit_trampoline` thread. Which Go code exits is not confirmed; the likely candidate is the Stealth/WStunnel proxy (`Proxy.xcframework`). The 6258 log has no exiting thread, so it neither confirms nor rules this out.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `DCf2XM42vUcB-tzmFnSFKs` | PacketTunnel | `-[PKService runUsingServiceListener:]` + 364 (PKService.m:219) | investigating | | 3.16.1 (6258, 6347) on iOS 27.3 beta; 6347 shows a Go-initiated `exit` on another thread (see above); 2026-11-13 |
| `CZBQ2IdFRxBF6SnHifToRn` | PacketTunnel | `-[PKService runUsingServiceListener:]` + 380 | investigating | | Same family as above until evidence splits them |
| `B5cRO6Zq9MeIpFuYFB4VSQ` | PacketTunnel | `-[PKService run]` + 328 (PKService.m:197) | investigating | | Same main-thread idle SIGABRT, older iOS (16.x) entry point; triaged 2026-W43 |
| `B-vlmiXaok1iy7eGxK6UKE` | PacketTunnel | PlugInKit (unsymbolicated) + 74928 | investigating | | Main thread idle in the run loop, SIGABRT, no app frame; triaged 2026-W43 |
| `DBXue5topexG5CvV-t4wfi` | PacketTunnel | PlugInKit (unsymbolicated) + 96576 | investigating | | As above |
| `CxLlZM2oN7_M2hDuAyHPar` | PacketTunnel | PlugInKit (unsymbolicated) + 106088 | investigating | | As above |
| `Dfb1cTtM3rQpMrNJp75kF9` | PacketTunnel | PlugInKit (no symbols) | investigating | | As above |
| `CGaclKJCT59jlOT0aiK_rI` | PacketTunnel | PlugInKit (unsymbolicated) + 103708 | investigating | | As above |
| `BzfdnMEusU8sVirO-A3a1o` | PacketTunnel | PlugInKit `~basic_string()` (string:1095) | investigating | | Main thread idle in the run loop, SIGABRT. The local symbolication pins WSNet and nlohmann symbols on `libsystem_kernel`/CoreFoundation addresses, so the named frames are wrong; 3.15.2, iOS 27.2; triaged 2026-W46 |
| `DDSpPVmbXbq4q5Ra7BwVwu` | PacketTunnel | PlugInKit (unsymbolicated) + 101528 | investigating | | As above |
| `HvmPjSeAl-DwM_EUd3lUH` | PacketTunnel | PlugInKit (unsymbolicated) + 103980 | investigating | | As above |
| `DVrOK28urfVJTD_sXnjUA3` | PacketTunnel | PlugInKit (unsymbolicated) + 98392 | investigating | | As above |
| `CP2EUO4Xf09LRdGbF_XQuD` | PacketTunnel | PlugInKit (unsymbolicated) + 106128 | investigating | | As above |
| `DbHZNhlkaU76YbRc9S64Dz` | PacketTunnel | `-[PKService runUsingServiceListener:]` + 336 (PKService.m:219) | investigating | | Same main-thread idle SIGABRT on iOS 17.7; Triaged 2026-W44 |
| `D2lxiAdS5iWU1yFWNzNqkF` | PacketTunnel | PlugInKit (unsymbolicated) + 103500 | investigating | | Main thread idle in the run loop, SIGABRT, while another thread is in Go's `runtime.exit_trampoline` via `crosscall2`; the same process-exit shape. 3.15.2 (5921) on iOS 18.2; triaged 2026-W47 |

### D. PacketTunnel Go-wait SIGABRT

Triggered thread waiting in the Go runtime while another thread runs `runtime.exit_trampoline` → `exit` → native destructors. May share C's process-exit cause; kept separate until shown.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `CiaUlfGIG4IOtyBXHSh8Ck` | PacketTunnel | `runtime.pthread_cond_wait_trampoline.abi0` (sys_darwin_arm64.s:433) | investigating | | |
| `D0krNU3jIqiEcDfKUBuNf0` | PacketTunnel | `runtime.(*mLockProfile).recordUnlock` (mprof.go:776) | investigating | | SIGABRT inside the Go runtime on the main thread; triaged 2026-W43 |
| `DazdTtI5wgJytzQlgly8Ob` | PacketTunnel | `wsnet::FailoverProbeExecutor::launchProbe()` → `~FailoverData()` | investigating | | wsnet failover probe tears down while another thread is in `runtime.exit_trampoline`, the same process-exit shape; triaged 2026-W43 |

### E. UIKit list-trait assertion

`_assertionFailure` in `UITraitCollection.CoreListMetricsEnvironment.userInterfaceIdiom` while a UITableView updates list metrics during a navigation transition. Originating screen not yet identified.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `D-Da8l-fOTBnP4Zg1cj1ay` | App | `UITraitCollection.CoreListMetricsEnvironment.userInterfaceIdiom.getter` | open | | |

### F. OpenVPN config edit index out of range

`ConfigurationsManager.editOpenVPNConfig` calls `lines.insert(protoLine, at: 2)`, `lines.insert(remoteLine, at: 3)` and `lines.insert(x509NameLine, at: 4)` (ConfigurationsManager+config.swift:338–343) without checking the template's length. An empty or truncated OpenVPN template traps with "Array index is out of range" on a background connect task. `EmergencyRepositoryImpl.swift:178` has the same pattern. Still present on `main` and in 3.15.1.

Apple splits this one crash across several signatures named after unrelated frames on other threads.

**Fixed by !1681** (`7d5d2486a`, merged 2026-10-26). A template too short for the fixed inserts now throws `invalidServerConfig`, so the connect fails over instead of crashing. It is in `release-branch-3.16.1`, so set the rows to `fixed` with the 3.16.1 App Store build once it ships.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `RJZiIZgpKXH6EuQ6iW4bl` | App | `ConfigurationsManager.editOpenVPNConfig` → `Array.insert(_:at:)` | fix-merged | | !1681, in 3.16.1; Triaged 2026-W43 |
| `BljQ0mRLjW9TTh36J2iWen` | App | Same; Apple names it `runtime.pthread_cond_wait_trampoline` | fix-merged | | !1681, in 3.16.1; Triaged 2026-W43 |
| `BfTDeG1_jU92lZMUlGX28J` | App | Same; Apple names it `runtime.kevent_trampoline` | fix-merged | | !1681, in 3.16.1; Triaged 2026-W43 |
| `C0gTzLa_neVn3KtHMAOmEx` | App | Same; Apple names it `swix::connection::send_and_await_reply` | fix-merged | | !1681, in 3.16.1; Triaged 2026-W43 |
| `DLv6v_kVaI3SezmMxhpnMD` | App | Same; Apple names it `-[UIEventFetcher threadMain]` | fix-merged | | !1681, in 3.16.1; Triaged 2026-W43 |
| `J3hvCSjfrM_vk4G5Zesu` | App | Same; Apple names it `wsnet::DnsResolver_cares::run()` | fix-merged | | !1681, in 3.16.1; Triaged 2026-W43 |
| `1WwuvepCLu5wH_JRfvGto` | App | Same; Apple names it `runtime.pthread_cond_timedwait_relative_np_trampoline` | fix-merged | | !1681, in 3.16.1; Triaged 2026-W44 |
| `CEIEbTpzq_ee4V3W9x_ZqV` | App | Same; Apple names it `wsnet::WSNet_impl::WSNet_impl()` lambda | fix-merged | | !1681, in 3.16.1; Triaged 2026-W44 |
| `DeTmi_IXuEoyZfHKp8dvOW` | App | Same; Apple names it `wsnet::DnsResolver_cares` invoke | fix-merged | | !1681, in 3.16.1; Triaged 2026-W44 |

### G. Server and location list inconsistencies

The legacy UIKit server, location and favourites lists (`ExpyTableView`) get out of step with their data: `endUpdates` throws "invalid number of sections" from `ExpyTableView.startAnimating(_:with:forSection:)` (ExpyTableView.swift:139), and data sources index past their arrays. The iOS home screen is being rebuilt in SwiftUI for v5, which removes these lists, so these are worth fixing only if 4.x keeps shipping.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `Q-FUVOa76Qv_EvPn3dBIr` | App | `_Bug_Detected_In_Client_Of_UITableView_Invalid_Number_Of_Sections` ← `ExpyTableView.startAnimating` | open | | Triaged 2026-W43 |
| `Mx60COyyOfQoHGwoys0vi` | App | Same, iOS 15 entry point | open | | Triaged 2026-W43 |
| `CVI6K8jMmVYkNQrOgN3S24` | App | Same; Apple names it `performCATransactionCommitAction` | open | | Triaged 2026-W43 |
| `BQ8ES9uUGwrgPEBJYToAaH` | App | `-[UITableView endUpdatesWithContext:]` assertion ← `ExpyTableView.startAnimating` | open | | Triaged 2026-W43 |
| `C7nbPlEfdquG_H92YnVeDk` | App | Same, unsymbolicated UIKit | open | | Triaged 2026-W43 |
| `GXkR1TmDqPu0a3aW0lY41` | App | Same, unsymbolicated UIKit | open | | Triaged 2026-W43 |
| `BiqaeNTWq2LKhXowtWzcJ6` | App | Index out of range in `ServerListTableViewDataSourceImpl.tableView(_:expandableCellForSection:)` (ServerListTableViewDataSource+Delegate.swift:255) | open | | Triaged 2026-W43 |
| `DdatH0BhzswymtNiDooGom` | App | Index out of range in `LocationsListTableViewDataSourceImpl.tableView(_:cellForRowAt:)` (LocationsListTableViewDelegate.swift:197) | open | | Triaged 2026-W43 |
| `CRf2YRrJBl7RM_vHdVeIhk` | App | Auto Layout exception in `BaseNodeCell.updateLayout()` (BaseNodeCell.swift:192) from the favourites list | open | | Triaged 2026-W43 |
| `BaZolSh1sicNoN7_-2jWd7` | App | SIGILL in Swift generic metadata lookup inside `MainViewController.reloadLocationsListTableView()` during a location search | open | | Legacy main screen only; Triaged 2026-W44 |
| `BEfv4AZCSuiiGFrEl9hBIN` | App | `-[UITableView endUpdatesWithContext:]` + 120 ← `ExpyTableView.startAnimating(_:with:forSection:)` (ExpyTableView.swift:139) ← `collapse(_:)` from `didSelectRowAt` | open | | Collapsing a section after the data changed; 3.15.2 (5921) on iOS 26.5.2; triaged 2026-W47 |
| `Cqi8BUHiKQjOO0KAW9RNZ5` | App | `_NSBitSetResize` assertion in Auto Layout ← `LocationListCell.updateLayout()` (LocationListCell.swift:141) ← `LocationsListTableViewDataSourceImpl.tableView(_:expandableCellForSection:)` | open | | Constraint activation while ExpyTableView builds a location cell, main thread; 3.15.2 (5921) on iOS 26.7.2; triaged 2026-W47 |

### H. Connect-error lookup on foreground

SIGSEGV inside NetworkExtension, reading a null field (address 0x28) while `ConfigurationsManager.getConnectError(manager:)` inspects a manager's connection. Reached from `LifecycleManager.appEnteredForeground()` → `disconnectToUpdateSession(source:)` (LifecycleManager.swift:159). Seen on iOS 16.0–16.1, so possibly an OS bug we hit through a manager that is no longer valid.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `D5E5nBeWvTIduWTHK6sePm` | App | libnetworkextension (unsymbolicated) + 25568 ← `ConfigurationsManager.getConnectError(manager:)` | open | | Triaged 2026-W43 |
| `CkaB3pX1RIaeIGKF_T7ug7` | App | libnetworkextension (unsymbolicated) + 24708 ← same path | open | | Triaged 2026-W43 |

### I. OpenVPN packet flow writes to a released socket

`CFSocketSendData` fails its type check (`__CFCheckCFInfoPACSignature`) when called from `-[OpenVPNPacketFlowBridge writePackets:protocols:toSocket:]` (OpenVPNPacketFlowBridge.mm:155) inside `startReading`'s packet loop. The socket has been released or invalidated while `NEPacketTunnelFlow` still delivers packets, most likely during tunnel teardown or reconnect.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `CTh0tGXa4S5GBfjqbKrcRT` | PacketTunnel | `-[OpenVPNPacketFlowBridge writePackets:protocols:toSocket:]` block (OpenVPNPacketFlowBridge.mm:155) | open | | Triaged 2026-W43 |
| `DkdeU85zqtEk-6ob6xk1L3` | PacketTunnel | Same; Apple files it under `NO_CRASH_STACK` | open | | Triaged 2026-W43 |

### J. WireGuard credentials written concurrently

`WgCredentials.saveGeneratedIP(ip:dns:ipV6:)` (WgCredentials.swift:123–130) assigns `address`, `addressV6` and `dns` with no synchronisation. Two connect attempts building a WireGuard config at once (`WireguardConfigRepositoryImpl.generateLocalIP`) race, and the old string is released twice (`_swift_release_dealloc` segfault). The `FTS4TableDefinition.compress.setter` frame is a mis-symbolicated thunk. Still present on `main`.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `CvLiAY2A2DCk070xpEvH95` | App | `_swift_release_dealloc` ← `WgCredentials.saveGeneratedIP` (WgCredentials.swift:125) | open | | Triaged 2026-W43 |
| `ZBbwte9hsn5bSmFN4buJG` | App | Same in the 3.14.x logs; Apple's `NO_CRASH_STACK` bucket also holds older, unrelated libxpc reports | open | | Triaged 2026-W43 |

### K. Unattributed exceptions

Uncaught exceptions with no frame of ours on the crashing thread, and unsymbolicated system frames. Parked here until a symbolicated log shows the caller: open the signature in Organizer, or symbolicate it with the matching dSYM.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `CAPXRPdRR4J2tu4jk5ja96` | App | Uncaught exception in a libdispatch block (thread 2) | open | | Main thread was in `ListSelectionView.drawGradientView` at the time; triaged 2026-W43 |
| `CtW8H53tnpfMSUFn0Ase8K` | App | Uncaught exception in a libdispatch block (thread 3) | open | | Main thread was reloading the favourites list; triaged 2026-W43 |
| `bFrKYUdDmS67AZOBxmhzw` | App | Uncaught exception in a libdispatch block (thread 3) | open | | Triaged 2026-W43 |
| `qxUZzoKCCPJUzXff7Q1Wn` | App | Uncaught exception in a libdispatch block (thread 5) | open | | Triaged 2026-W43 |
| `BTnvtV5Sq4E4piwpE3rbju` | App | UIKit exception on the main run loop, unsymbolicated | open | | iOS 15.7; triaged 2026-W43 |
| `tanDShNvpdyl28yv6yxX4` | App | UIKit exception on the main run loop, unsymbolicated | open | | iOS 16.6; triaged 2026-W43 |
| `BDki_zdrZhfWTL6FHZgebp` | App | Uncaught exception in a libdispatch block (thread 5) | open | | Main thread was presenting the main view (`WindowSetupServiceImpl.presentMainView`); Triaged 2026-W44 |
| `py2LwETjjHQxONVjN945M` | App | Uncaught exception in `_dispatch_client_callout` (thread 9) | open | | Triaged 2026-W44 |
| `Bf5ExM0oHGC2fzk7lljaSg` | App | libswift_Concurrency (unsymbolicated) + 201792 | open | | SIGSEGV on a concurrency worker thread, no other frames; 3.15.2 on iOS 15.2.1; triaged 2026-W46 |
| `CziT70w9tUwqeX8rO--j1x` | App | libswift_Concurrency (unsymbolicated) + 198872 | open | | As above, iOS 15.0; triaged 2026-W46 |
| `DRC2bHzITf-G-wLYsDMRLb` | App | `objc_msgSend` in `__UIViewNoteTraitsDidChangeRecursively` | open | | Main thread, a released view in the window hierarchy while iOS takes the app-switcher snapshot; no frame of ours; iOS 15.8.8; triaged 2026-W46 |
| `aqf_jmcjHfj0alp4dQbxG` | App | `-[UIResponder doesNotRecognizeSelector:]` from `-[UIScrollView _notifyDidScroll]` | open | | A table view's scroll delegate answers with the wrong object during a scroll animation (likely a released delegate); the log doesn't name the selector or table; iOS 16.7; triaged 2026-W46 |
| `kcSM-SnBBc57k6syIzoR5` | App | SIGILL in `nanov2_allocate_from_block` ← `Publishers.ReceiveOn.Inner.receive` | open | | Heap corruption: malloc faults while Combine schedules a `CurrentValueSubject` value, so the frame is the victim, not the cause; iOS 15.8.8; triaged 2026-W46 |
| `DmsTL4josQQGsQZMuQG5BA` | WireGuardTunnel | Uncaught exception in a libdispatch block (thread 2) | open | | Triaged 2026-W44 |
| `CbuuI9h7lLlFzQIUKSPzm` | App | SIGSEGV inside Swift Concurrency, unsymbolicated | open | | 3.15.1 on iOS 15.1; Triaged 2026-W44 |
| `DFILnfdbz9zhgfgYMKX09X` | App | Heap corruption detected while Observation tracks an access (`_xzm_corruption_detected`) | open | | The corruption happened earlier, elsewhere; Triaged 2026-W44 |
| `DK12y_26mCZaMEpVOAweHZ` | PacketTunnel | RunningBoardServices "Application Triggered Fault" on a dispatch queue | open | | System assertion in the extension; Triaged 2026-W44 |
| `4sX5nQ1c_dJ5p4lc1De1A` | App | `_BSXPCDecodeObject` exception in RunningBoardServices ← `-[PKHostPlugIn startPlugInRequest:…]` | open | | The app starting an extension; RunningBoard fails to decode the process state it got back. No frame of ours on the thread. 3.15.2 (5921) on iOS 26.5.2; triaged 2026-W47 |
| `B1cI9KJn0jJWiuQaL7i67G` | WireGuardTunnel | `objc_retain` SIGSEGV in `-[NEExtensionProviderContext _principalObject]` ← `stopWithReason:` | open | | The system asks the tunnel to stop after its provider object is gone. No frame of ours. 3.15.2 (5921) on iOS 16.7.16; triaged 2026-W47 |
| `CeVvzeNA-CZGUCCN67_atk` | App | `doesNotRecognizeSelector:` (+264) ← `-[UIScrollView _notifyDidScroll]` during a table scroll animation | open | | A scroll callback reaches an object that isn't the delegate any more (released list delegate); same mechanism as `aqf_jmcjHfj0alp4dQbxG`. No frame of ours. 3.15.2 (5921) on iOS 26.6.2; triaged 2026-W47 |

### M. Plan upgrade layout constraints

SnapKit's `equalToSuperview()` asserts when `PlanUpgradeViewController.layoutSubsriptionDeepNoteView()` runs on rotation (`viewWillTransition` → `updateViewSpacing`, PlanUgradeViewController+UI.swift:302) while the view isn't in a superview yet.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `C6h9F7Dq8hJZAH2AzFBkB` | App | `ConstraintMakerRelatable.equalToSuperview` assertion ← `PlanUpgradeViewController.layoutSubsriptionDeepNoteView()` | open | | Triaged 2026-W44 |

### N. Anti-censorship params replaced concurrently

`AntiCensorshipRepositoryImpl.refreshParams()` (AntiCensorshipRepository.swift:178) assigns `unlockParams` from an unstructured `Task` with no synchronisation, and `refreshParams()` can also be called directly, past the `isRefreshing` guard in `tryRefresh()`. Two refreshes, or a refresh and a reader, overlap, and the old `[UnblockWgParams]` is released twice (`destroy for UnblockWgParams` ← `_swift_release_dealloc`). The `Statement.execute(arguments:)` name on the signature is a mis-symbolicated frame. Fixed on `main` by !1755 (#1254): refreshes run on the main actor, so `unlockParams` is only replaced there.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `CBu61543tt08c9rvRAG0Ik` | App | `_swift_release_dealloc` ← `destroy for UnblockWgParams` ← `closure #1 in AntiCensorshipRepositoryImpl.refreshParams()` | fix-merged | | 3.15.2 on iOS 26.6; triaged 2026-W46. !1755 (`9cba0e336`), not in 3.16.1; first ships in 3.17.0 |

### O. IKEv2 credentials read while being replaced

`ConfigurationsManager.buildIKEv2Config(location:)` (ConfigurationsManager+config.swift:174) reads `credentialsRepository.ikev2Crendentials` and base64-decodes the username off the `CredentialsRepositoryImpl` actor (the `@preconcurrency` conformance lets the synchronous getter run on any thread). A credentials refresh replaces the value on the actor at the same time, and the string being bridged is freed (`swift_unknownObjectRetain` trap in `Data(base64Encoded:)`). #1235 (`b69e52ff8`, in `release-branch-3.16.1`) moves the writes onto the actor but not this read, so it isn't expected to fix this. Fixed on `main` by !1772 (#1255): the IKEv2 and OpenVPN credential getters are `async`, so the reads run on the actor too.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `f9eWgT2PzTpqDF1gIWBYH` | App | `String.base64Decoded()` (String+Extension.swift:25) ← `buildIKEv2Config` | fix-merged | | 3.15.2 on iOS 18.7.8; triaged 2026-W46. !1772 (`3447a8d95`), not in 3.16.1; first ships in 3.17.0 |

### X. External / out of scope

Crashes caused by code we do not ship. Tracked so the report stops flagging them.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `Cp1938x3_mpoGNuQDeypCc` | WireGuardTunnel | DYLD: `CydiaSubstrate.framework` not loaded | external | | Jailbreak tweak injected into the extension; see #1142 |
| `BtmkhtKY1uPyIGnNSMe4dX` | App | Stack overflow in `-[TIKeyboardLayout _encodeCGRect:forKey:withCoder:]` | external | | Keyboard (TextInput) encoding on iOS 15.8, no app frame; triaged 2026-W43 |
| `CgRaN_1nEjXPewZbIy43t` | App | `dyld` allocator SIGKILL in `ImageIO IIO_ReaderHandler::buildPluginList()` | external | | System image-plugin loading, no app frame; triaged 2026-W43 |
| `mtSg3-aCfvKbZ1npD2ZrD` | App | CODESIGNING invalid page in `dyld` from BoardServices | external | | System framework load, no app frame; triaged 2026-W43 |
| `Bej4UIsEEQVUQlkd8xwNNC` | HomeWidget | SIGBUS in `swift_checkMetadataState` ← WidgetKit | external | | WidgetKit type lookup, no widget frame; triaged 2026-W43 |
| `D1OhWr1Amnkvf5HNzZH-5k` | App | SIGTRAP in `AGXATelemetry::collectAndReset` (AGXMetalG15) ← `-[__NSCFNumber stringValue]` | external | | Apple's GPU driver telemetry on a background queue; the main thread was idle in `MainViewController.loadLatencyValues`. iOS 18.7.1; triaged 2026-W47 |

## tvOS

### L. tvOS UI updated off the main thread

UIKit work runs on a background thread, and Core Animation then commits that transaction off the main thread. In the symbolicated reports a Combine sink in `SignUpViewModelImpl.prepareUserData(ignoreError:)` (SignUpViewModel.swift:357) changes view state from a background queue, which trips `UIFocusSystem`/`setHidden` (`-[UIApplication _performAfterCATransactionCommits…]` assertion). The Auto Layout asserts have no frame of ours but show the same background `CA::Transaction::commit`, so they are filed here until a log says otherwise. All on 1.0.4.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `6yvesC-6v7OOC4ZjM6VRz` | App | `-[UIApplication _performAfterCATransactionCommitsWithLegacyRunloopObserverBasedTiming:block:]` + 204 ← `SignUpViewModelImpl.prepareUserData` | open | | Triaged 2026-W43 |
| `C0-7YiWBJA3NTOmroi3Dqr` | App | Same, + 208 | open | | Triaged 2026-W43 |
| `DF3Jm2JaGsfRyv7x4bDP3B` | App | `_AssertAutoLayoutOnAllowedThreadsOnly` + 316 from a background CA transaction | open | | Triaged 2026-W43 |
| `OcNWCpYcRdC7jP3F4NpwH` | App | `_AssertAutoLayoutOnAllowedThreadsOnly` + 312 | open | | Triaged 2026-W43 |
| `CjdG5GjSmOupNAIGZjy6At` | App | CoreAutoLayout (unsymbolicated) + 45912 | open | | Triaged 2026-W43 |

### P. tvOS side menu forces a layout during a focus update

`ServerListViewController.didUpdateFocus(in:with:)` calls `changeSideMenuVisibility(isExpanded:)`, which runs `view.layoutIfNeeded()` inside `UIView.animate`. That layout makes the location collection view reuse the cell that is losing focus while the focus update is still being delivered, and `UIFocusSystem` asserts (`_focusEnvironmentWillDisappear:remainingInHierarchy:`). Main thread, so not family L. Fixed on `main` by !1756 (#1256): the side menu animates with the focus update's coordinator instead of forcing a layout.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `CIp5FozLEGhxl4w6YqAi4G` | App | `closure #1 in UIView._layoutSubviewsWithObservationTracking()` ← `ServerListViewController.changeSideMenuVisibility` | fix-merged | | 1.0.6 (5929) on tvOS 26.6.1, 9 logs; triaged 2026-W46. !1756 (`3524d1bd7`); first ships in tvOS 1.0.8 |
