# Crash report

Generated 2026-11-10 12:52 UTC by `scripts/crashes.py report`. Counts come from Xcode Organizer and only cover the last 3 releases; `14d` is the last 14 days.

## iOS

- Organizer data refreshed: 2026-11-10 (0 days ago)
- Releases covered: 3.16.1, 3.15.3, 3.15.2
- Crashes in the last 14 days: 167 across 25 signatures
- Not covered: 6 crashes across 2 signatures seen only on versions before 3.15.2 or on internal builds

### Needs attention (0)

Nothing new, untriaged or regressed.

### Tracked, still occurring (25)

| Signature | Process | Crash point | 14d | By release (last 365d) | Refreshed | Tracker |
|---|---|---|---:|---|---|---|
| `DCf2XM42vUcB-tzmFnSFKs` | PacketTunnel | PlugInKit: -[PKService runUsingServiceListener:] + 364 (PKService.m:219) | 65 | 3.15.2 (5921): 65 | 2026-11-10 | C · investigating |
| `CZBQ2IdFRxBF6SnHifToRn` | PacketTunnel | PlugInKit: -[PKService runUsingServiceListener:] + 380 | 31 | 3.15.2 (5921): 31 | 2026-11-10 | C · investigating |
| `CiaUlfGIG4IOtyBXHSh8Ck` | PacketTunnel | PacketTunnel: runtime.pthread_cond_wait_trampoline.abi0 + 24 (sys_darwin_arm64.s:433) | 15 | 3.15.2 (5921): 15 | 2026-11-10 | D · investigating |
| `CkRmKmHIy-sCxUQPW_Unht` | App | Windscribe: FileLogSegmentWriter.append(_:to:) + 4 (<compiler-generated>:143) | 12 | 3.15.2 (5921): 12 | 2026-11-10 | A · fix-merged |
| `D-Da8l-fOTBnP4Zg1cj1ay` | App | UIKitCore: UITraitCollection.CoreListMetricsEnvironment.userInterfaceIdiom.getter + 388 (_UIListMetrics+Extensions.swift) | 8 | 3.15.2 (5921): 8 | 2026-11-10 | E · open |
| `DdatH0BhzswymtNiDooGom` | App | Windscribe: specialized Array._checkSubscript(_:wasNativeTypeChecked:) (<compiler-generated>) | 5 | 3.15.2 (5921): 5 | 2026-11-10 | G · open |
| `CTh0tGXa4S5GBfjqbKrcRT` | PacketTunnel | PacketTunnel: __59-[OpenVPNPacketFlowBridge writePackets:protocols:toSocket:]_block_invoke + 136 (OpenVPNPacketFlowBridge.mm:155) | 4 | 3.15.2 (5921): 4 | 2026-11-10 | I · open |
| `BzfdnMEusU8sVirO-A3a1o` | PacketTunnel | PlugInKit: std::__1::basic_string<char, std::__1::char_traits<char>, std::__1::allocator<char>>::~basic_string() + 12 (string:1095) | 3 | 3.15.2 (5921): 3 | 2026-11-10 | C · investigating |
| `DkdeU85zqtEk-6ob6xk1L3` | PacketTunnel | PacketTunnel: NO_CRASH_STACK | 3 | 3.15.2 (5921): 3 | 2026-11-10 | I · open |
| `B5cRO6Zq9MeIpFuYFB4VSQ` | PacketTunnel | PlugInKit: -[PKService run] + 328 (PKService.m:197) | 2 | 3.15.2 (5921): 2 | 2026-11-10 | C · investigating |
| `CGaclKJCT59jlOT0aiK_rI` | PacketTunnel | PlugInKit: 0x1cb54b000 + 103708 | 2 | 3.15.2 (5921): 2 | 2026-11-10 | C · investigating |
| `CbuuI9h7lLlFzQIUKSPzm` | App | libswift_Concurrency.dylib: 0x1ea8a7000 + 198892 | 2 | 3.15.2 (5921): 2 | 2026-11-10 | K · open |
| `CeTBM4rZiETYHs4CfwSHlI` | App | RealmSwift: +[RLMRealm realmWithConfiguration:confinedTo:error:]::$_1::operator()(std::__1::shared_ptr<realm::Realm>, std::__1::shared_ptr<realm::Realm>, realm::Schema&) const + 352 (RLMRealm.mm:474) | 2 | 3.15.2 (5921): 2 | 2026-11-10 | B · fix-merged |
| `CxLlZM2oN7_M2hDuAyHPar` | PacketTunnel | PlugInKit: 0x1bc9c4000 + 106088 | 2 | 3.15.2 (5921): 2 | 2026-11-10 | C · investigating |
| `B-vlmiXaok1iy7eGxK6UKE` | PacketTunnel | PlugInKit: 0x1d7153000 + 74928 | 1 | 3.15.2 (5921): 1 | 2026-11-10 | C · investigating |
| `Bf5ExM0oHGC2fzk7lljaSg` | App | libswift_Concurrency.dylib: 0x1e816a000 + 201792 | 1 | 3.15.2 (5921): 1 | 2026-11-10 | K · open |
| `CBu61543tt08c9rvRAG0Ik` | App | Windscribe: Statement.execute(arguments:) + 20 (Statement.swift:562) | 1 | 3.15.2 (5921): 1 | 2026-11-10 | N · open |
| `CziT70w9tUwqeX8rO--j1x` | App | libswift_Concurrency.dylib: 0x1e8eae000 + 198872 | 1 | 3.15.2 (5921): 1 | 2026-11-10 | K · open |
| `D5E5nBeWvTIduWTHK6sePm` | App | libnetworkextension.dylib: 0x23525f000 + 25568 | 1 | 3.15.2 (5921): 1 | 2026-11-10 | H · open |
| `DRC2bHzITf-G-wLYsDMRLb` | App | UIKitCore: __UIViewNoteTraitsDidChangeRecursively + 92 (UIView.m:6490) | 1 | 3.15.2 (5921): 1 | 2026-11-10 | K · open |
| `Q-FUVOa76Qv_EvPn3dBIr` | App | UIKitCore: -[UITableView _Bug_Detected_In_Client_Of_UITableView_Invalid_Number_Of_Sections:] + 96 (UITableView.m:2619) | 1 | 3.15.2 (5921): 1 | 2026-11-10 | G · open |
| `RJZiIZgpKXH6EuQ6iW4bl` | App | Windscribe: specialized Array._checkIndex(_:) | 1 | 3.15.2 (5921): 1 | 2026-11-10 | F · open |
| `aqf_jmcjHfj0alp4dQbxG` | App | UIKitCore: -[UIResponder doesNotRecognizeSelector:] + 232 (UIResponder.m:698) | 1 | 3.15.2 (5921): 1 | 2026-11-10 | K · open |
| `f9eWgT2PzTpqDF1gIWBYH` | App | Windscribe: String.base64Decoded() + 92 (String+Extension.swift:25) | 1 | 3.15.2 (5921): 1 | 2026-11-10 | O · open |
| `kcSM-SnBBc57k6syIzoR5` | App | Combine: Publishers.ReceiveOn.Inner.receive(_:) + 584 (ReceiveOn.swift:160) | 1 | 3.15.2 (5921): 1 | 2026-11-10 | K · open |

### Tracked, quiet or not refreshed (46)

No crashes in the covered releases for 14 days, or Organizer has not refreshed them. Candidates to mark `verified` once the fixed build has enough sessions.

| Signature | Process | Crash point | 14d | By release (last 365d) | Refreshed | Tracker |
|---|---|---|---:|---|---|---|
| `1WwuvepCLu5wH_JRfvGto` | App | Windscribe: runtime.pthread_cond_timedwait_relative_np_trampoline.abi0 + 28 | 0 | — | 2026-10-26 | F · open |
| `B-E09zkeLgm5qBPcV8DIFb` | WireGuardTunnel | WireGuardTunnel: FileLogSegmentWriter.append(_:to:) + 20 (<compiler-generated>:143) | 0 | — | 2026-10-26 | A · fix-merged |
| `BDki_zdrZhfWTL6FHZgebp` | App | libdispatch.dylib: 0x1a8f15000 + 17172 | 0 | — | 2026-10-26 | K · open |
| `BQ8ES9uUGwrgPEBJYToAaH` | App | UIKitCore: -[UITableView endUpdatesWithContext:] + 116 (UITableView.m:8407) | 0 | — | 2026-10-20 | G · open |
| `BTnvtV5Sq4E4piwpE3rbju` | App | UIKitCore: 0x183862000 + 5793068 | 0 | — | 2026-10-26 | K · open |
| `BaZolSh1sicNoN7_-2jWd7` | App | Windscribe: default argument 2 of OS_dispatch_queue.async(group:qos:flags:execute:) + 80 (MainViewController+LocationList.swift:24) | 0 | — | 2026-10-26 | G · open |
| `BenjicgTYFG2PBYrFOcqJX` | WireGuardTunnel | WireGuardTunnel: FileLoggerImpl.writeLogsToFile(_:) + 2228 (FileLoggerImpl.swift:304) | 0 | — | 2026-10-26 | A · fixed |
| `BfTDeG1_jU92lZMUlGX28J` | App | Windscribe: runtime.kevent_trampoline.abi0 + 40 | 0 | — | 2026-10-26 | F · open |
| `BiqaeNTWq2LKhXowtWzcJ6` | App | Windscribe: specialized Array._checkSubscript(_:wasNativeTypeChecked:) + 4 (<compiler-generated>) | 0 | — | 2026-10-20 | G · open |
| `BljQ0mRLjW9TTh36J2iWen` | App | Windscribe: runtime.pthread_cond_wait_trampoline.abi0 + 24 | 0 | — | 2026-10-26 | F · open |
| `C0gTzLa_neVn3KtHMAOmEx` | App | libAudioToolboxUtility.dylib: swix::connection::send_and_await_reply(swix::encode_message const&) + 280 | 0 | — | 2026-10-20 | F · open |
| `C6h9F7Dq8hJZAH2AzFBkB` | App | Windscribe: static ConstraintMaker.prepareConstraints(item:closure:) + 4 (<compiler-generated>) | 0 | — | 2026-10-26 | M · open |
| `C7nbPlEfdquG_H92YnVeDk` | App | UIKitCore: 0x19f7df000 + 7854324 | 0 | — | 2026-10-26 | G · open |
| `CAPXRPdRR4J2tu4jk5ja96` | App | libdispatch.dylib:  + -1 | 0 | — | 2026-10-26 | K · open |
| `CEIEbTpzq_ee4V3W9x_ZqV` | App | wsnet: wsnet::WSNet_impl::WSNet_impl()::'lambda'()::operator()() const + 8 (wsnet.cpp:37) | 0 | — | 2026-10-26 | F · open |
| `CP2EUO4Xf09LRdGbF_XQuD` | PacketTunnel | PlugInKit: 0x1bb539000 + 106128 | 0 | — | 2026-10-20 | C · investigating |
| `CRf2YRrJBl7RM_vHdVeIhk` | App | CoreAutoLayout: 0x1cb27f000 + 183932 | 0 | — | 2026-10-20 | G · open |
| `CVI6K8jMmVYkNQrOgN3S24` | App | UIKitCore: performCATransactionCommitAction + 308 | 0 | — | 2026-10-27 | G · open |
| `Ccb_V6YX1MQPWgendwVXfd` | PacketTunnel | PacketTunnel: FileLoggerImpl.writeLogsToFile(_:) + 2228 (FileLoggerImpl.swift:304) | 0 | — | 2026-10-26 | A · fixed |
| `CkaB3pX1RIaeIGKF_T7ug7` | App | libnetworkextension.dylib: 0x1fbd97000 + 24708 | 0 | — | 2026-10-26 | H · open |
| `CtW8H53tnpfMSUFn0Ase8K` | App | libdispatch.dylib: 0x1a7553000 + 15848 | 0 | — | 2026-10-26 | K · open |
| `CvLiAY2A2DCk070xpEvH95` | App | Windscribe: FTS4TableDefinition.compress.setter + 60 (<compiler-generated>) | 0 | — | 2026-10-26 | J · open |
| `D0krNU3jIqiEcDfKUBuNf0` | PacketTunnel | PacketTunnel: runtime.(*mLockProfile).recordUnlock + 48 (mprof.go:776) | 0 | — | 2026-10-26 | D · investigating |
| `DBXue5topexG5CvV-t4wfi` | PacketTunnel | PlugInKit: 0x1c1a57000 + 96576 | 0 | — | 2026-10-26 | C · investigating |
| `DDSpPVmbXbq4q5Ra7BwVwu` | PacketTunnel | PlugInKit: 0x1bdcb7000 + 101528 | 0 | — | 2026-10-26 | C · investigating |
| `DF3Jm2JaGsfRyv7x4bDP3B` | App | CoreAutoLayout: _AssertAutoLayoutOnAllowedThreadsOnly + 316 (NSISEngine.m) | 0 | — | 2025-12-18 | L · open |
| `DFILnfdbz9zhgfgYMKX09X` | App | libswiftObservation.dylib: specialized Set.insert(_:) + 8 | 0 | — | 2026-10-26 | K · open |
| `DK12y_26mCZaMEpVOAweHZ` | PacketTunnel | RunningBoardServices: 0x1a3f22000 + 139908 | 0 | — | 2026-10-26 | K · open |
| `DLv6v_kVaI3SezmMxhpnMD` | App | UIKitCore: -[UIEventFetcher threadMain] + 420 | 0 | — | 2026-10-26 | F · open |
| `DVrOK28urfVJTD_sXnjUA3` | PacketTunnel | PlugInKit: 0x1fcc05000 + 98392 | 0 | — | 2026-10-26 | C · investigating |
| `DaKSp1JtCefmSCk9CMPCdV` | HomeWidget | HomeWidgetExtension: FileLoggerImpl.writeLogsToFile(_:) + 2220 (FileLoggerImpl.swift:304) | 0 | — | 2026-10-26 | A · fixed |
| `DazdTtI5wgJytzQlgly8Ob` | PacketTunnel | PlugInKit: std::__1::basic_string<char, std::__1::char_traits<char>, std::__1::allocator<char>>::~basic_string() + 8 (string:2302) | 0 | — | 2026-10-26 | D · investigating |
| `DbHZNhlkaU76YbRc9S64Dz` | PacketTunnel | PlugInKit: -[PKService runUsingServiceListener:] + 336 (PKService.m:219) | 0 | — | 2026-10-26 | C · investigating |
| `DeTmi_IXuEoyZfHKp8dvOW` | App | wsnet: decltype(*static_cast<wsnet::DnsResolver_cares*&>(fp0).*fp()) std::__1::__invoke<void (wsnet::DnsResolver_cares::*&)(), wsnet::DnsResolver_cares*&, void>(void (wsnet::DnsResolver_cares::*&)(), wsne... + 24 (type_traits:3859) | 0 | — | 2026-10-26 | F · open |
| `Dfb1cTtM3rQpMrNJp75kF9` | PacketTunnel | PlugInKit:  + -1 | 0 | — | 2026-10-26 | C · investigating |
| `DmsTL4josQQGsQZMuQG5BA` | WireGuardTunnel | libdispatch.dylib: 0x196f4a000 + 16612 | 0 | — | 2026-10-26 | K · open |
| `GXkR1TmDqPu0a3aW0lY41` | App | UIKitCore: 0x1a302c000 + 3491376 | 0 | — | 2026-10-20 | G · open |
| `HvmPjSeAl-DwM_EUd3lUH` | PacketTunnel | PlugInKit: 0x1c4971000 + 103980 | 0 | — | 2026-10-26 | C · investigating |
| `J3hvCSjfrM_vk4G5Zesu` | App | wsnet: void std::__1::condition_variable::wait<wsnet::DnsResolver_cares::run()::$_0>(std::__1::unique_lock<std::__1::mutex>&, wsnet::DnsResolver_cares::run()::$_0) + 32 (__mutex_base:404) | 0 | — | 2026-10-20 | F · open |
| `J9cuDaCmIEsnKwzn10xng` | App | Windscribe: closure #1 in FileLoggerImpl.flushLogBuffer(completion:) + 136 (FileLoggerImpl.swift:265) | 0 | — | 2026-10-26 | A · fixed |
| `Mx60COyyOfQoHGwoys0vi` | App | UIKitCore: -[UITableView _Bug_Detected_In_Client_Of_UITableView_Invalid_Number_Of_Sections:] + 128 (UITableView.m:2581) | 0 | — | 2026-10-20 | G · open |
| `ZBbwte9hsn5bSmFN4buJG` | App | Windscribe: NO_CRASH_STACK | 0 | — | 2026-10-26 | J · open |
| `bFrKYUdDmS67AZOBxmhzw` | App | libdispatch.dylib: 0x19c4f0000 + 16064 | 0 | — | 2026-10-26 | K · open |
| `py2LwETjjHQxONVjN945M` | App | libdispatch.dylib: _dispatch_client_callout + 40 (object.m:563) | 0 | — | 2026-10-26 | K · open |
| `qxUZzoKCCPJUzXff7Q1Wn` | App | libdispatch.dylib: 0x192c0c000 + 404692 | 0 | — | 2026-10-20 | K · open |
| `tanDShNvpdyl28yv6yxX4` | App | UIKitCore: 0x1a9322000 + 14066164 | 0 | — | 2026-10-26 | K · open |

## tvOS

- Organizer data refreshed: 2026-11-10 (0 days ago)
- Releases covered: 1.0.7, 1.0.6, 1.0.5
- Crashes in the last 14 days: 2 across 1 signatures

### Needs attention (0)

Nothing new, untriaged or regressed.

### Tracked, still occurring (1)

| Signature | Process | Crash point | 14d | By release (last 365d) | Refreshed | Tracker |
|---|---|---|---:|---|---|---|
| `CIp5FozLEGhxl4w6YqAi4G` | App | UIKitCore: closure #1 in UIView._layoutSubviewsWithObservationTracking() + 8 | 2 | 1.0.6 (5929): 2 | 2026-11-10 | P · open |

### Tracked, quiet or not refreshed (5)

No crashes in the covered releases for 14 days, or Organizer has not refreshed them. Candidates to mark `verified` once the fixed build has enough sessions.

| Signature | Process | Crash point | 14d | By release (last 365d) | Refreshed | Tracker |
|---|---|---|---:|---|---|---|
| `6yvesC-6v7OOC4ZjM6VRz` | App | UIKitCore: -[UIApplication _performAfterCATransactionCommitsWithLegacyRunloopObserverBasedTiming:block:] + 204 | 0 | — | 2026-10-26 | L · open |
| `C0-7YiWBJA3NTOmroi3Dqr` | App | UIKitCore: -[UIApplication _performAfterCATransactionCommitsWithLegacyRunloopObserverBasedTiming:block:] + 208 | 0 | — | 2026-10-26 | L · open |
| `CjdG5GjSmOupNAIGZjy6At` | App | CoreAutoLayout: 0x1d5564000 + 45912 | 0 | — | 2026-10-26 | L · open |
| `DF3Jm2JaGsfRyv7x4bDP3B` | App | CoreAutoLayout: _AssertAutoLayoutOnAllowedThreadsOnly + 316 | 0 | — | 2026-10-26 | L · open |
| `OcNWCpYcRdC7jP3F4NpwH` | App | CoreAutoLayout: _AssertAutoLayoutOnAllowedThreadsOnly + 312 | 0 | — | 2026-10-26 | L · open |
