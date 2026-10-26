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
| `CkRmKmHIy-sCxUQPW_Unht` | App | `FileLogSegmentWriter.append(_:to:)` (FileLogSegmentStore.swift:149), `writeData:` exception | fix-merged | | New in 3.15.1 (5420); fixed on `main` by !1616, not yet shipped; Triaged 2026-W44 |
| `B-E09zkeLgm5qBPcV8DIFb` | WireGuardTunnel | Same in the tunnel's logger | fix-merged | | New in 3.15.1 (5420); !1616 not yet shipped; Triaged 2026-W44 |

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
| `B5cRO6Zq9MeIpFuYFB4VSQ` | PacketTunnel | `-[PKService run]` + 328 (PKService.m:197) | investigating | | Same main-thread idle SIGABRT, older iOS (16.x) entry point; triaged 2026-W43 |
| `B-vlmiXaok1iy7eGxK6UKE` | PacketTunnel | PlugInKit (unsymbolicated) + 74928 | investigating | | Main thread idle in the run loop, SIGABRT, no app frame; triaged 2026-W43 |
| `DBXue5topexG5CvV-t4wfi` | PacketTunnel | PlugInKit (unsymbolicated) + 96576 | investigating | | As above |
| `CxLlZM2oN7_M2hDuAyHPar` | PacketTunnel | PlugInKit (unsymbolicated) + 106088 | investigating | | As above |
| `Dfb1cTtM3rQpMrNJp75kF9` | PacketTunnel | PlugInKit (no symbols) | investigating | | As above |
| `CGaclKJCT59jlOT0aiK_rI` | PacketTunnel | PlugInKit (unsymbolicated) + 103708 | investigating | | As above |
| `DDSpPVmbXbq4q5Ra7BwVwu` | PacketTunnel | PlugInKit (unsymbolicated) + 101528 | investigating | | As above |
| `HvmPjSeAl-DwM_EUd3lUH` | PacketTunnel | PlugInKit (unsymbolicated) + 103980 | investigating | | As above |
| `DVrOK28urfVJTD_sXnjUA3` | PacketTunnel | PlugInKit (unsymbolicated) + 98392 | investigating | | As above |
| `CP2EUO4Xf09LRdGbF_XQuD` | PacketTunnel | PlugInKit (unsymbolicated) + 106128 | investigating | | As above |
| `DbHZNhlkaU76YbRc9S64Dz` | PacketTunnel | `-[PKService runUsingServiceListener:]` + 336 (PKService.m:219) | investigating | | Same main-thread idle SIGABRT on iOS 17.7; Triaged 2026-W44 |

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

**Fix in review: !1681** (2026-10-26). A template too short for the fixed inserts now throws `invalidServerConfig`, so the connect fails over instead of crashing. Set the rows to `fix-merged` when it merges and to `fixed` with the first release that ships it.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `RJZiIZgpKXH6EuQ6iW4bl` | App | `ConfigurationsManager.editOpenVPNConfig` → `Array.insert(_:at:)` | open | | Triaged 2026-W43 |
| `BljQ0mRLjW9TTh36J2iWen` | App | Same; Apple names it `runtime.pthread_cond_wait_trampoline` | open | | Triaged 2026-W43 |
| `BfTDeG1_jU92lZMUlGX28J` | App | Same; Apple names it `runtime.kevent_trampoline` | open | | Triaged 2026-W43 |
| `C0gTzLa_neVn3KtHMAOmEx` | App | Same; Apple names it `swix::connection::send_and_await_reply` | open | | Triaged 2026-W43 |
| `DLv6v_kVaI3SezmMxhpnMD` | App | Same; Apple names it `-[UIEventFetcher threadMain]` | open | | Triaged 2026-W43 |
| `J3hvCSjfrM_vk4G5Zesu` | App | Same; Apple names it `wsnet::DnsResolver_cares::run()` | open | | Triaged 2026-W43 |
| `1WwuvepCLu5wH_JRfvGto` | App | Same; Apple names it `runtime.pthread_cond_timedwait_relative_np_trampoline` | open | | Triaged 2026-W44 |
| `CEIEbTpzq_ee4V3W9x_ZqV` | App | Same; Apple names it `wsnet::WSNet_impl::WSNet_impl()` lambda | open | | Triaged 2026-W44 |
| `DeTmi_IXuEoyZfHKp8dvOW` | App | Same; Apple names it `wsnet::DnsResolver_cares` invoke | open | | Triaged 2026-W44 |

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
| `DmsTL4josQQGsQZMuQG5BA` | WireGuardTunnel | Uncaught exception in a libdispatch block (thread 2) | open | | Triaged 2026-W44 |
| `CbuuI9h7lLlFzQIUKSPzm` | App | SIGSEGV inside Swift Concurrency, unsymbolicated | open | | 3.15.1 on iOS 15.1; Triaged 2026-W44 |
| `DFILnfdbz9zhgfgYMKX09X` | App | Heap corruption detected while Observation tracks an access (`_xzm_corruption_detected`) | open | | The corruption happened earlier, elsewhere; Triaged 2026-W44 |
| `DK12y_26mCZaMEpVOAweHZ` | PacketTunnel | RunningBoardServices "Application Triggered Fault" on a dispatch queue | open | | System assertion in the extension; Triaged 2026-W44 |

### M. Plan upgrade layout constraints

SnapKit's `equalToSuperview()` asserts when `PlanUpgradeViewController.layoutSubsriptionDeepNoteView()` runs on rotation (`viewWillTransition` → `updateViewSpacing`, PlanUgradeViewController+UI.swift:302) while the view isn't in a superview yet.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `C6h9F7Dq8hJZAH2AzFBkB` | App | `ConstraintMakerRelatable.equalToSuperview` assertion ← `PlanUpgradeViewController.layoutSubsriptionDeepNoteView()` | open | | Triaged 2026-W44 |

### X. External / out of scope

Crashes caused by code we do not ship. Tracked so the report stops flagging them.

| Signature | Process | Crash point | Status | Fixed in | MR / notes |
| --- | --- | --- | --- | --- | --- |
| `Cp1938x3_mpoGNuQDeypCc` | WireGuardTunnel | DYLD: `CydiaSubstrate.framework` not loaded | external | | Jailbreak tweak injected into the extension; see #1142 |
| `BtmkhtKY1uPyIGnNSMe4dX` | App | Stack overflow in `-[TIKeyboardLayout _encodeCGRect:forKey:withCoder:]` | external | | Keyboard (TextInput) encoding on iOS 15.8, no app frame; triaged 2026-W43 |
| `CgRaN_1nEjXPewZbIy43t` | App | `dyld` allocator SIGKILL in `ImageIO IIO_ReaderHandler::buildPluginList()` | external | | System image-plugin loading, no app frame; triaged 2026-W43 |
| `mtSg3-aCfvKbZ1npD2ZrD` | App | CODESIGNING invalid page in `dyld` from BoardServices | external | | System framework load, no app frame; triaged 2026-W43 |
| `Bej4UIsEEQVUQlkd8xwNNC` | HomeWidget | SIGBUS in `swift_checkMetadataState` ← WidgetKit | external | | WidgetKit type lookup, no widget frame; triaged 2026-W43 |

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
