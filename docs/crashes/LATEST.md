# Crash report

Generated 2026-10-26 11:56 UTC by `scripts/crashes.py report`. Counts come from Xcode Organizer and only cover the last 3 releases; `14d` is the last 14 days.

## iOS

- Organizer data refreshed: 2026-10-26 (0 days ago)
- Releases covered: 3.15.1, 3.14.2, 3.14.1
- Crashes in the last 14 days: 799 across 66 signatures
- Not covered: 533 crashes across 47 signatures seen only on versions before 3.14.1 or on internal builds

### Needs attention (2)

| Signature | Process | Crash point | 14d | By release (last 365d) | Refreshed | Tracker |
|---|---|---|---:|---|---|---|
| `B-E09zkeLgm5qBPcV8DIFb` | WireGuardTunnel | WireGuardTunnel: FileLogSegmentWriter.append(_:to:) + 20 (<compiler-generated>:143) | 1 | 3.15.1 (5420): 1 | 2026-10-26 | new in 3.15.1 |
| `CkRmKmHIy-sCxUQPW_Unht` | App | Windscribe: FileLogSegmentWriter.append(_:to:) + 4 (<compiler-generated>:143) | 1 | 3.15.1 (5420): 1 | 2026-10-26 | new in 3.15.1 |

### Tracked, still occurring (60)

| Signature | Process | Crash point | 14d | By release (last 365d) | Refreshed | Tracker |
|---|---|---|---:|---|---|---|
| `DCf2XM42vUcB-tzmFnSFKs` | PacketTunnel | PlugInKit: -[PKService runUsingServiceListener:] + 364 (PKService.m:219) | 222 | 3.15.1 (5420): 6, 3.15.1 (5156): 1, 3.14.2 (5342): 311, … | 2026-10-26 | C · investigating |
| `CZBQ2IdFRxBF6SnHifToRn` | PacketTunnel | PlugInKit: -[PKService runUsingServiceListener:] + 380 (PKService.m:219) | 160 | 3.15.1 (5420): 3, 3.15.1 (5156): 1, 3.14.2 (5342): 231, … | 2026-10-26 | C · investigating |
| `CiaUlfGIG4IOtyBXHSh8Ck` | PacketTunnel | PacketTunnel: runtime.pthread_cond_wait_trampoline.abi0 + 24 (sys_darwin_arm64.s:433) | 121 | 3.15.1 (5420): 2, 3.15.1 (5156): 1, 3.14.2 (5342): 161, … | 2026-10-26 | D · investigating |
| `J9cuDaCmIEsnKwzn10xng` | App | Windscribe: closure #1 in FileLoggerImpl.flushLogBuffer(completion:) + 136 (FileLoggerImpl.swift:265) | 108 | 3.15.1 (5156): 1, 3.14.2 (5342): 153, 3.14.1 (4861): 91 | 2026-10-26 | A · fixed |
| `D-Da8l-fOTBnP4Zg1cj1ay` | App | UIKitCore: UITraitCollection.CoreListMetricsEnvironment.userInterfaceIdiom.getter + 388 (_UIListMetrics+Extensions.swift) | 23 | 3.14.2 (5342): 35, 3.14.1 (4861): 23 | 2026-10-26 | E · open |
| `BenjicgTYFG2PBYrFOcqJX` | WireGuardTunnel | WireGuardTunnel: FileLoggerImpl.writeLogsToFile(_:) + 2228 (FileLoggerImpl.swift:304) | 21 | 3.15.1 (5156): 1, 3.14.2 (5342): 25, 3.14.1 (4861): 37 | 2026-10-26 | A · fixed |
| `CTh0tGXa4S5GBfjqbKrcRT` | PacketTunnel | PacketTunnel: __59-[OpenVPNPacketFlowBridge writePackets:protocols:toSocket:]_block_invoke + 136 (OpenVPNPacketFlowBridge.mm:155) | 21 | 3.14.2 (5342): 27, 3.14.1 (4861): 5 | 2026-10-26 | I · open |
| `DkdeU85zqtEk-6ob6xk1L3` | PacketTunnel | PacketTunnel: NO_CRASH_STACK | 14 | 3.14.2 (5342): 26, 3.14.1 (4861): 3 | 2026-10-26 | I · open |
| `B5cRO6Zq9MeIpFuYFB4VSQ` | PacketTunnel | PlugInKit: -[PKService run] + 328 (PKService.m:197) | 12 | 3.14.2 (5342): 13, 3.14.1 (4861): 9 | 2026-10-26 | C · investigating |
| `CeTBM4rZiETYHs4CfwSHlI` | App | RealmSwift: +[RLMRealm realmWithConfiguration:confinedTo:error:]::$_1::operator()(std::__1::shared_ptr<realm::Realm>, std::__1::shared_ptr<realm::Realm>, realm::Schema&) const + 352 (RLMRealm.mm:474) | 6 | 3.14.2 (5342): 7, 3.14.1 (4861): 8 | 2026-10-26 | B · fix-merged |
| `ZBbwte9hsn5bSmFN4buJG` | App | Windscribe: NO_CRASH_STACK | 5 | 3.14.2 (5342): 6, 3.14.1 (4861): 4, 3.14.1 (4810): 2, … | 2026-10-26 | J · open |
| `CxLlZM2oN7_M2hDuAyHPar` | PacketTunnel | PlugInKit: 0x1c1120000 + 106088 | 5 | 3.14.2 (5342): 5 | 2026-10-26 | C · investigating |
| `Ccb_V6YX1MQPWgendwVXfd` | PacketTunnel | PacketTunnel: FileLoggerImpl.writeLogsToFile(_:) + 2228 (FileLoggerImpl.swift:304) | 4 | 3.15.1 (5156): 1, 3.14.2 (5342): 5, 3.14.1 (4861): 4 | 2026-10-26 | A · fixed |
| `DaKSp1JtCefmSCk9CMPCdV` | HomeWidget | HomeWidgetExtension: FileLoggerImpl.writeLogsToFile(_:) + 2220 (FileLoggerImpl.swift:304) | 4 | 3.14.2 (5342): 6, 3.14.1 (4861): 3 | 2026-10-26 | A · fixed |
| `DBXue5topexG5CvV-t4wfi` | PacketTunnel | PlugInKit: 0x1c1a57000 + 96576 | 4 | 3.14.2 (5342): 5, 3.14.1 (4861): 2 | 2026-10-26 | C · investigating |
| `D5E5nBeWvTIduWTHK6sePm` | App | libnetworkextension.dylib: 0x1e8bb1000 + 25568 | 3 | 3.14.2 (5342): 6, 3.14.1 (4861): 7 | 2026-10-26 | H · open |
| `B-vlmiXaok1iy7eGxK6UKE` | PacketTunnel | PlugInKit: 0x1bbd26000 + 74928 | 3 | 3.14.2 (5342): 6, 3.14.1 (4861): 4 | 2026-10-26 | C · investigating |
| `CVI6K8jMmVYkNQrOgN3S24` | App | UIKitCore: performCATransactionCommitAction + 308 | 3 | 3.15.1 (5420): 1, 3.14.2 (5342): 3, 3.14.1 (4861): 4 | 2026-10-26 | G · open |
| `DDSpPVmbXbq4q5Ra7BwVwu` | PacketTunnel | PlugInKit: 0x1bdcb7000 + 101528 | 3 | 3.14.2 (5342): 3, 3.14.1 (4861): 1 | 2026-10-26 | C · investigating |
| `Dfb1cTtM3rQpMrNJp75kF9` | PacketTunnel | PlugInKit:  + -1 | 3 | 3.14.2 (5342): 3 | 2026-10-26 | C · investigating |
| `RJZiIZgpKXH6EuQ6iW4bl` | App | Windscribe: specialized Array._checkIndex(_:) | 2 | 3.14.2 (5342): 3, 3.14.1 (4861): 4 | 2026-10-26 | F · open |
| `BljQ0mRLjW9TTh36J2iWen` | App | Windscribe: runtime.pthread_cond_wait_trampoline.abi0 + 24 | 2 | 3.14.2 (5342): 3, 3.14.1 (4861): 2 | 2026-10-26 | F · open |
| `CkaB3pX1RIaeIGKF_T7ug7` | App | libnetworkextension.dylib: 0x1fbd97000 + 24708 | 2 | 3.14.2 (5342): 4, 3.14.1 (4861): 1 | 2026-10-26 | H · open |
| `CGaclKJCT59jlOT0aiK_rI` | PacketTunnel | PlugInKit: 0x1c1353000 + 103708 | 2 | 3.14.2 (5342): 1, 3.14.1 (4861): 3 | 2026-10-20 | C · investigating |
| `CvLiAY2A2DCk070xpEvH95` | App | Windscribe: FTS4TableDefinition.compress.setter + 60 (<compiler-generated>) | 2 | 3.14.2 (5342): 3 | 2026-10-26 | J · open |
| `DLv6v_kVaI3SezmMxhpnMD` | App | UIKitCore: -[UIEventFetcher threadMain] + 420 | 2 | 3.14.2 (5342): 2, 3.14.1 (4861): 1 | 2026-10-26 | F · open |
| `1WwuvepCLu5wH_JRfvGto` | App | Windscribe: runtime.pthread_cond_timedwait_relative_np_trampoline.abi0 + 28 | 2 | 3.14.2 (5342): 2 | 2026-10-26 | F · open |
| `CAPXRPdRR4J2tu4jk5ja96` | App | libdispatch.dylib:  + -1 | 2 | 3.14.2 (5342): 2 | 2026-10-26 | K · open |
| `DdatH0BhzswymtNiDooGom` | App | Windscribe: specialized Array._checkSubscript(_:wasNativeTypeChecked:) (<compiler-generated>) | 1 | 3.14.2 (5342): 1, 3.14.1 (4861): 4 | 2026-10-26 | G · open |
| `BQ8ES9uUGwrgPEBJYToAaH` | App | UIKitCore: -[UITableView endUpdatesWithContext:] + 116 (UITableView.m:8407) | 1 | 3.14.2 (5342): 2, 3.14.1 (4861): 2 | 2026-10-20 | G · open |
| `C0gTzLa_neVn3KtHMAOmEx` | App | libAudioToolboxUtility.dylib: swix::connection::send_and_await_reply(swix::encode_message const&) + 280 | 1 | 3.14.2 (5342): 1, 3.14.1 (4861): 3 | 2026-10-20 | F · open |
| `CEIEbTpzq_ee4V3W9x_ZqV` | App | wsnet: wsnet::WSNet_impl::WSNet_impl()::'lambda'()::operator()() const + 8 (wsnet.cpp:37) | 1 | 3.14.2 (5342): 1, 3.14.1 (4861): 3 | 2026-10-26 | F · open |
| `HvmPjSeAl-DwM_EUd3lUH` | PacketTunnel | PlugInKit: 0x1c4971000 + 103980 | 1 | 3.14.2 (5342): 2, 3.14.1 (4861): 2 | 2026-10-26 | C · investigating |
| `BfTDeG1_jU92lZMUlGX28J` | App | Windscribe: runtime.kevent_trampoline.abi0 + 40 | 1 | 3.14.2 (5342): 1, 3.14.1 (4861): 1 | 2026-10-26 | F · open |
| `DVrOK28urfVJTD_sXnjUA3` | PacketTunnel | PlugInKit: 0x1fcc05000 + 98392 | 1 | 3.14.2 (5342): 2 | 2026-10-26 | C · investigating |
| `DazdTtI5wgJytzQlgly8Ob` | PacketTunnel | PlugInKit: std::__1::basic_string<char, std::__1::char_traits<char>, std::__1::allocator<char>>::~basic_string() + 8 (string:2302) | 1 | 3.14.2 (5342): 1, 3.14.1 (4861): 1 | 2026-10-26 | D · investigating |
| `DbHZNhlkaU76YbRc9S64Dz` | PacketTunnel | PlugInKit: -[PKService runUsingServiceListener:] + 336 (PKService.m:219) | 1 | 3.14.1 (4861): 2 | 2026-10-26 | C · investigating |
| `Q-FUVOa76Qv_EvPn3dBIr` | App | UIKitCore: -[UITableView _Bug_Detected_In_Client_Of_UITableView_Invalid_Number_Of_Sections:] + 96 (UITableView.m:2619) | 1 | 3.14.1 (4861): 2 | 2026-10-20 | G · open |
| `BDki_zdrZhfWTL6FHZgebp` | App | libdispatch.dylib: 0x1a8f15000 + 17172 | 1 | 3.14.1 (4861): 1 | 2026-10-26 | K · open |
| `BTnvtV5Sq4E4piwpE3rbju` | App | UIKitCore: 0x183862000 + 5793068 | 1 | 3.14.2 (5342): 1 | 2026-10-26 | K · open |
| `BaZolSh1sicNoN7_-2jWd7` | App | Windscribe: default argument 2 of OS_dispatch_queue.async(group:qos:flags:execute:) + 80 (MainViewController+LocationList.swift:24) | 1 | 3.14.2 (5342): 1 | 2026-10-26 | G · open |
| `BiqaeNTWq2LKhXowtWzcJ6` | App | Windscribe: specialized Array._checkSubscript(_:wasNativeTypeChecked:) + 4 (<compiler-generated>) | 1 | 3.14.2 (5342): 1 | 2026-10-20 | G · open |
| `C6h9F7Dq8hJZAH2AzFBkB` | App | Windscribe: static ConstraintMaker.prepareConstraints(item:closure:) + 4 (<compiler-generated>) | 1 | 3.14.2 (5342): 1 | 2026-10-26 | M · open |
| `C7nbPlEfdquG_H92YnVeDk` | App | UIKitCore: 0x19f7df000 + 7854324 | 1 | 3.14.2 (5342): 1 | 2026-10-26 | G · open |
| `CP2EUO4Xf09LRdGbF_XQuD` | PacketTunnel | PlugInKit: 0x1bb539000 + 106128 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | C · investigating |
| `CRf2YRrJBl7RM_vHdVeIhk` | App | CoreAutoLayout: 0x1cb27f000 + 183932 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | G · open |
| `CbuuI9h7lLlFzQIUKSPzm` | App | libswift_Concurrency.dylib: 0x1ea8a7000 + 198892 | 1 | 3.15.1 (5420): 1 | 2026-10-26 | K · open |
| `CtW8H53tnpfMSUFn0Ase8K` | App | libdispatch.dylib: 0x1a428f000 + 15848 | 1 | 3.14.2 (5342): 1 | 2026-10-26 | K · open |
| `D0krNU3jIqiEcDfKUBuNf0` | PacketTunnel | PacketTunnel: runtime.(*mLockProfile).recordUnlock + 48 (mprof.go:776) | 1 | 3.14.2 (5342): 1 | 2026-10-26 | D · investigating |
| `DFILnfdbz9zhgfgYMKX09X` | App | libswiftObservation.dylib: specialized Set.insert(_:) + 8 | 1 | 3.14.2 (5342): 1 | 2026-10-26 | K · open |
| `DK12y_26mCZaMEpVOAweHZ` | PacketTunnel | RunningBoardServices: 0x1a3f22000 + 139908 | 1 | 3.14.2 (5342): 1 | 2026-10-26 | K · open |
| `DeTmi_IXuEoyZfHKp8dvOW` | App | wsnet: decltype(*static_cast<wsnet::DnsResolver_cares*&>(fp0).*fp()) std::__1::__invoke<void (wsnet::DnsResolver_cares::*&)(), wsnet::DnsResolver_cares*&, void>(void (wsnet::DnsResolver_cares::*&)(), wsne... + 24 (type_traits:3859) | 1 | 3.14.2 (5342): 1 | 2026-10-26 | F · open |
| `DmsTL4josQQGsQZMuQG5BA` | WireGuardTunnel | libdispatch.dylib: 0x196f4a000 + 16612 | 1 | 3.14.2 (5342): 1 | 2026-10-26 | K · open |
| `GXkR1TmDqPu0a3aW0lY41` | App | UIKitCore: 0x1a302c000 + 3491376 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | G · open |
| `J3hvCSjfrM_vk4G5Zesu` | App | wsnet: void std::__1::condition_variable::wait<wsnet::DnsResolver_cares::run()::$_0>(std::__1::unique_lock<std::__1::mutex>&, wsnet::DnsResolver_cares::run()::$_0) + 32 (__mutex_base:404) | 1 | 3.14.2 (5342): 1 | 2026-10-20 | F · open |
| `Mx60COyyOfQoHGwoys0vi` | App | UIKitCore: -[UITableView _Bug_Detected_In_Client_Of_UITableView_Invalid_Number_Of_Sections:] + 128 (UITableView.m:2581) | 1 | 3.14.2 (5342): 1 | 2026-10-20 | G · open |
| `bFrKYUdDmS67AZOBxmhzw` | App | libdispatch.dylib: 0x19c4f0000 + 16064 | 1 | 3.14.2 (5342): 1 | 2026-10-26 | K · open |
| `py2LwETjjHQxONVjN945M` | App | libdispatch.dylib: _dispatch_client_callout + 40 (object.m:563) | 1 | 3.14.2 (5342): 1 | 2026-10-26 | K · open |
| `qxUZzoKCCPJUzXff7Q1Wn` | App | libdispatch.dylib: 0x192c0c000 + 404692 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | K · open |
| `tanDShNvpdyl28yv6yxX4` | App | UIKitCore: 0x1a9322000 + 14066164 | 1 | 3.14.2 (5342): 1 | 2026-10-26 | K · open |

External (not our code): 4 crashes in 14 days across 4 signatures.

### Tracked, quiet or not refreshed (1)

No crashes in the covered releases for 14 days, or Organizer has not refreshed them. Candidates to mark `verified` once the fixed build has enough sessions.

| Signature | Process | Crash point | 14d | By release (last 365d) | Refreshed | Tracker |
|---|---|---|---:|---|---|---|
| `DF3Jm2JaGsfRyv7x4bDP3B` | App | CoreAutoLayout: _AssertAutoLayoutOnAllowedThreadsOnly + 316 (NSISEngine.m) | 0 | — | 2025-12-18 | L · open |

## tvOS

- Organizer data refreshed: 2026-10-26 (0 days ago)
- Releases covered: 1.0.5, 1.0.4, 1.0.2
- Crashes in the last 14 days: 59 across 5 signatures
- Not covered: 2 crashes across 2 signatures seen only on versions before 1.0.2 or on internal builds

### Needs attention (0)

Nothing new, untriaged or regressed.

### Tracked, still occurring (5)

| Signature | Process | Crash point | 14d | By release (last 365d) | Refreshed | Tracker |
|---|---|---|---:|---|---|---|
| `DF3Jm2JaGsfRyv7x4bDP3B` | App | CoreAutoLayout: _AssertAutoLayoutOnAllowedThreadsOnly + 316 | 28 | 1.0.4 (5419): 26, 1.0.4 (5302): 1, 1.0.4 (5282): 1 | 2026-10-26 | L · open |
| `6yvesC-6v7OOC4ZjM6VRz` | App | UIKitCore: -[UIApplication _performAfterCATransactionCommitsWithLegacyRunloopObserverBasedTiming:block:] + 204 | 16 | 1.0.4 (5419): 16 | 2026-10-26 | L · open |
| `OcNWCpYcRdC7jP3F4NpwH` | App | CoreAutoLayout: _AssertAutoLayoutOnAllowedThreadsOnly + 312 | 10 | 1.0.4 (5419): 10 | 2026-10-26 | L · open |
| `C0-7YiWBJA3NTOmroi3Dqr` | App | UIKitCore: -[UIApplication _performAfterCATransactionCommitsWithLegacyRunloopObserverBasedTiming:block:] + 208 | 3 | 1.0.4 (5419): 3 | 2026-10-26 | L · open |
| `CjdG5GjSmOupNAIGZjy6At` | App | CoreAutoLayout: 0x1d5564000 + 45912 | 2 | 1.0.4 (5419): 2 | 2026-10-26 | L · open |
