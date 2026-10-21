# Crash report

Generated 2026-10-20 16:06 UTC by `scripts/crashes.py report`. Counts come from Xcode Organizer and only cover the last 3 releases; `14d` is the last 14 days.

## iOS

- Organizer data refreshed: 2026-10-20 (0 days ago)
- Releases covered: 3.15.1, 3.14.2, 3.14.1
- Crashes in the last 14 days: 780 across 52 signatures
- Not covered: 538 crashes across 48 signatures seen only on versions before 3.14.1 or on internal builds

### Needs attention (44)

| Signature | Process | Crash point | 14d | By release (last 365d) | Refreshed | Tracker |
|---|---|---|---:|---|---|---|
| `DkdeU85zqtEk-6ob6xk1L3` | PacketTunnel | PacketTunnel: NO_CRASH_STACK | 17 | 3.14.2 (5342): 21, 3.14.1 (4861): 3 | 2026-10-20 | untriaged |
| `CTh0tGXa4S5GBfjqbKrcRT` | PacketTunnel | PacketTunnel: __59-[OpenVPNPacketFlowBridge writePackets:protocols:toSocket:]_block_invoke + 136 (OpenVPNPacketFlowBridge.mm:155) | 16 | 3.14.2 (5342): 17, 3.14.1 (4861): 5 | 2026-10-20 | untriaged |
| `B5cRO6Zq9MeIpFuYFB4VSQ` | PacketTunnel | PlugInKit: -[PKService run] + 328 (PKService.m:197) | 5 | 3.14.2 (5342): 7, 3.14.1 (4861): 8 | 2026-10-20 | untriaged |
| `D5E5nBeWvTIduWTHK6sePm` | App | libnetworkextension.dylib: 0x1e8bb1000 + 25568 | 5 | 3.14.2 (5342): 6, 3.14.1 (4861): 7 | 2026-10-20 | untriaged |
| `ZBbwte9hsn5bSmFN4buJG` | App | Windscribe: NO_CRASH_STACK | 4 | 3.14.2 (5342): 4, 3.14.1 (4861): 4, 3.14.1 (4810): 2, … | 2026-10-20 | untriaged |
| `B-vlmiXaok1iy7eGxK6UKE` | PacketTunnel | PlugInKit: 0x1bbd26000 + 74928 | 4 | 3.14.2 (5342): 6, 3.14.1 (4861): 4 | 2026-10-20 | untriaged |
| `DaKSp1JtCefmSCk9CMPCdV` | HomeWidget | HomeWidgetExtension: FileLoggerImpl.writeLogsToFile(_:) + 2220 (FileLoggerImpl.swift:304) | 3 | 3.14.2 (5342): 4, 3.14.1 (4861): 2 | 2026-10-20 | untriaged |
| `DBXue5topexG5CvV-t4wfi` | PacketTunnel | PlugInKit: 0x1c1a57000 + 96576 | 3 | 3.14.2 (5342): 3, 3.14.1 (4861): 2 | 2026-10-20 | untriaged |
| `CxLlZM2oN7_M2hDuAyHPar` | PacketTunnel | PlugInKit: 0x1c1120000 + 106088 | 3 | 3.14.2 (5342): 3 | 2026-10-20 | untriaged |
| `Dfb1cTtM3rQpMrNJp75kF9` | PacketTunnel | PlugInKit:  + -1 | 3 | 3.14.2 (5342): 3 | 2026-10-20 | untriaged |
| `CVI6K8jMmVYkNQrOgN3S24` | App | UIKitCore: performCATransactionCommitAction + 308 | 2 | 3.14.2 (5342): 2, 3.14.1 (4861): 4 | 2026-10-20 | untriaged |
| `RJZiIZgpKXH6EuQ6iW4bl` | App | Windscribe: specialized Array._checkIndex(_:) | 2 | 3.14.2 (5342): 2, 3.14.1 (4861): 4 | 2026-10-20 | untriaged |
| `BljQ0mRLjW9TTh36J2iWen` | App | Windscribe: runtime.pthread_cond_wait_trampoline.abi0 + 24 | 2 | 3.14.2 (5342): 2, 3.14.1 (4861): 2 | 2026-10-20 | untriaged |
| `CGaclKJCT59jlOT0aiK_rI` | PacketTunnel | PlugInKit: 0x1c1353000 + 103708 | 2 | 3.14.2 (5342): 1, 3.14.1 (4861): 3 | 2026-10-20 | untriaged |
| `CkaB3pX1RIaeIGKF_T7ug7` | App | libnetworkextension.dylib: 0x1fbd97000 + 24708 | 2 | 3.14.2 (5342): 3, 3.14.1 (4861): 1 | 2026-10-20 | untriaged |
| `CtW8H53tnpfMSUFn0Ase8K` | App | libdispatch.dylib: 0x1a7553000 + 15848 | 2 | 3.14.2 (5342): 2, 3.14.1 (4861): 1 | 2026-10-20 | untriaged |
| `DDSpPVmbXbq4q5Ra7BwVwu` | PacketTunnel | PlugInKit: 0x1bdcb7000 + 101528 | 2 | 3.14.2 (5342): 2, 3.14.1 (4861): 1 | 2026-10-20 | untriaged |
| `CvLiAY2A2DCk070xpEvH95` | App | Windscribe: FTS4TableDefinition.compress.setter + 60 (<compiler-generated>) | 2 | 3.14.2 (5342): 2 | 2026-10-20 | untriaged |
| `DdatH0BhzswymtNiDooGom` | App | Windscribe: specialized Array._checkSubscript(_:wasNativeTypeChecked:) (<compiler-generated>) | 1 | 3.14.2 (5342): 1, 3.14.1 (4861): 4 | 2026-10-20 | untriaged |
| `BQ8ES9uUGwrgPEBJYToAaH` | App | UIKitCore: -[UITableView endUpdatesWithContext:] + 116 (UITableView.m:8407) | 1 | 3.14.2 (5342): 2, 3.14.1 (4861): 2 | 2026-10-20 | untriaged |
| `C0gTzLa_neVn3KtHMAOmEx` | App | libAudioToolboxUtility.dylib: swix::connection::send_and_await_reply(swix::encode_message const&) + 280 | 1 | 3.14.2 (5342): 1, 3.14.1 (4861): 3 | 2026-10-20 | untriaged |
| `HvmPjSeAl-DwM_EUd3lUH` | PacketTunnel | PlugInKit: 0x1c4971000 + 103980 | 1 | 3.14.2 (5342): 2, 3.14.1 (4861): 2 | 2026-10-20 | untriaged |
| `BfTDeG1_jU92lZMUlGX28J` | App | Windscribe: runtime.kevent_trampoline.abi0 + 40 | 1 | 3.14.2 (5342): 1, 3.14.1 (4861): 1 | 2026-10-20 | untriaged |
| `DLv6v_kVaI3SezmMxhpnMD` | App | UIKitCore: -[UIEventFetcher threadMain] + 420 | 1 | 3.14.2 (5342): 1, 3.14.1 (4861): 1 | 2026-10-20 | untriaged |
| `DVrOK28urfVJTD_sXnjUA3` | PacketTunnel | PlugInKit: 0x1fcc05000 + 98392 | 1 | 3.14.2 (5342): 2 | 2026-10-20 | untriaged |
| `DazdTtI5wgJytzQlgly8Ob` | PacketTunnel | PlugInKit: std::__1::basic_string<char, std::__1::char_traits<char>, std::__1::allocator<char>>::~basic_string() + 8 (string:2302) | 1 | 3.14.2 (5342): 1, 3.14.1 (4861): 1 | 2026-10-20 | untriaged |
| `Q-FUVOa76Qv_EvPn3dBIr` | App | UIKitCore: -[UITableView _Bug_Detected_In_Client_Of_UITableView_Invalid_Number_Of_Sections:] + 96 (UITableView.m:2619) | 1 | 3.14.1 (4861): 2 | 2026-10-20 | untriaged |
| `BTnvtV5Sq4E4piwpE3rbju` | App | UIKitCore: 0x183862000 + 5793068 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `Bej4UIsEEQVUQlkd8xwNNC` | HomeWidget | WidgetKit: specialized _allocateUninitializedArray<A>(_:) + 20 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `BiqaeNTWq2LKhXowtWzcJ6` | App | Windscribe: specialized Array._checkSubscript(_:wasNativeTypeChecked:) + 4 (<compiler-generated>) | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `BtmkhtKY1uPyIGnNSMe4dX` | App | TextInput: -[TIKeyboardLayout _encodeCGRect:forKey:withCoder:] + 116 (TIKeyboardLayout.m:160) | 1 | 3.14.1 (4861): 1 | 2026-10-20 | untriaged |
| `C7nbPlEfdquG_H92YnVeDk` | App | UIKitCore: 0x19f7df000 + 7854324 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `CAPXRPdRR4J2tu4jk5ja96` | App | libdispatch.dylib:  + -1 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `CP2EUO4Xf09LRdGbF_XQuD` | PacketTunnel | PlugInKit: 0x1bb539000 + 106128 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `CRf2YRrJBl7RM_vHdVeIhk` | App | CoreAutoLayout: 0x1cb27f000 + 183932 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `CgRaN_1nEjXPewZbIy43t` | App | ImageIO: IIO_ReaderHandler::buildPluginList() + 204 (IIOReaderHandler.cpp:827) | 1 | 3.14.1 (4861): 1 | 2026-10-20 | untriaged |
| `D0krNU3jIqiEcDfKUBuNf0` | PacketTunnel | PacketTunnel: runtime.(*mLockProfile).recordUnlock + 48 (mprof.go:776) | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `GXkR1TmDqPu0a3aW0lY41` | App | UIKitCore: 0x1a302c000 + 3491376 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `J3hvCSjfrM_vk4G5Zesu` | App | wsnet: void std::__1::condition_variable::wait<wsnet::DnsResolver_cares::run()::$_0>(std::__1::unique_lock<std::__1::mutex>&, wsnet::DnsResolver_cares::run()::$_0) + 32 (__mutex_base:404) | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `Mx60COyyOfQoHGwoys0vi` | App | UIKitCore: -[UITableView _Bug_Detected_In_Client_Of_UITableView_Invalid_Number_Of_Sections:] + 128 (UITableView.m:2581) | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `bFrKYUdDmS67AZOBxmhzw` | App | libdispatch.dylib: 0x19c4f0000 + 16064 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `mtSg3-aCfvKbZ1npD2ZrD` | App | ???: 0x0 + 8690253856 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `qxUZzoKCCPJUzXff7Q1Wn` | App | libdispatch.dylib: 0x192c0c000 + 404692 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |
| `tanDShNvpdyl28yv6yxX4` | App | UIKitCore: 0x1a9322000 + 14066164 | 1 | 3.14.2 (5342): 1 | 2026-10-20 | untriaged |

### Tracked, still occurring (8)

| Signature | Process | Crash point | 14d | By release (last 365d) | Refreshed | Tracker |
|---|---|---|---:|---|---|---|
| `DCf2XM42vUcB-tzmFnSFKs` | PacketTunnel | PlugInKit: -[PKService runUsingServiceListener:] + 364 (PKService.m:219) | 209 | 3.15.1 (5156): 1, 3.14.2 (5342): 228, 3.14.1 (4861): 139, … | 2026-10-20 | C · investigating |
| `CZBQ2IdFRxBF6SnHifToRn` | PacketTunnel | PlugInKit: -[PKService runUsingServiceListener:] + 380 | 175 | 3.15.1 (5156): 1, 3.14.2 (5342): 181, 3.14.1 (4861): 125, … | 2026-10-20 | C · investigating |
| `CiaUlfGIG4IOtyBXHSh8Ck` | PacketTunnel | PacketTunnel: runtime.pthread_cond_wait_trampoline.abi0 + 24 (sys_darwin_arm64.s:433) | 127 | 3.15.1 (5156): 1, 3.14.2 (5342): 128, 3.14.1 (4861): 64 | 2026-10-20 | D · investigating |
| `J9cuDaCmIEsnKwzn10xng` | App | Windscribe: closure #1 in FileLoggerImpl.flushLogBuffer(completion:) + 136 (FileLoggerImpl.swift:265) | 112 | 3.14.2 (5342): 120, 3.14.1 (4861): 89 | 2026-10-20 | A · fixed |
| `D-Da8l-fOTBnP4Zg1cj1ay` | App | UIKitCore: UITraitCollection.CoreListMetricsEnvironment.userInterfaceIdiom.getter + 388 (_UIListMetrics+Extensions.swift) | 26 | 3.14.2 (5342): 27, 3.14.1 (4861): 23 | 2026-10-20 | E · open |
| `BenjicgTYFG2PBYrFOcqJX` | WireGuardTunnel | WireGuardTunnel: FileLoggerImpl.writeLogsToFile(_:) + 2228 (FileLoggerImpl.swift:304) | 19 | 3.15.1 (5156): 1, 3.14.2 (5342): 18, 3.14.1 (4861): 36 | 2026-10-20 | A · fixed |
| `Ccb_V6YX1MQPWgendwVXfd` | PacketTunnel | PacketTunnel: FileLoggerImpl.writeLogsToFile(_:) + 2228 (FileLoggerImpl.swift:304) | 5 | 3.15.1 (5156): 1, 3.14.2 (5342): 4, 3.14.1 (4861): 4 | 2026-10-20 | A · fixed |
| `CeTBM4rZiETYHs4CfwSHlI` | App | RealmSwift: +[RLMRealm realmWithConfiguration:confinedTo:error:]::$_1::operator()(std::__1::shared_ptr<realm::Realm>, std::__1::shared_ptr<realm::Realm>, realm::Schema&) const + 352 (RLMRealm.mm:474) | 2 | 3.14.2 (5342): 4, 3.14.1 (4861): 8 | 2026-10-20 | B · fix-merged |

## tvOS

- Organizer data refreshed: 2026-10-20 (0 days ago)
- Releases covered: 1.0.5, 1.0.4, 1.0.2
- Crashes in the last 14 days: 56 across 5 signatures
- Not covered: 2 crashes across 2 signatures seen only on versions before 1.0.2 or on internal builds

### Needs attention (5)

| Signature | Process | Crash point | 14d | By release (last 365d) | Refreshed | Tracker |
|---|---|---|---:|---|---|---|
| `DF3Jm2JaGsfRyv7x4bDP3B` | App | CoreAutoLayout: _AssertAutoLayoutOnAllowedThreadsOnly + 316 | 28 | 1.0.4 (5419): 26, 1.0.4 (5302): 1, 1.0.4 (5282): 1 | 2026-10-20 | untriaged |
| `6yvesC-6v7OOC4ZjM6VRz` | App | UIKitCore: -[UIApplication _performAfterCATransactionCommitsWithLegacyRunloopObserverBasedTiming:block:] + 204 | 15 | 1.0.4 (5419): 15 | 2026-10-20 | untriaged |
| `OcNWCpYcRdC7jP3F4NpwH` | App | CoreAutoLayout: _AssertAutoLayoutOnAllowedThreadsOnly + 312 | 8 | 1.0.4 (5419): 8 | 2026-10-20 | untriaged |
| `C0-7YiWBJA3NTOmroi3Dqr` | App | UIKitCore: -[UIApplication _performAfterCATransactionCommitsWithLegacyRunloopObserverBasedTiming:block:] + 208 | 3 | 1.0.4 (5419): 3 | 2026-10-20 | untriaged |
| `CjdG5GjSmOupNAIGZjy6At` | App | CoreAutoLayout: 0x1d5564000 + 45912 | 2 | 1.0.4 (5419): 2 | 2026-10-20 | untriaged |

### Tracked, still occurring (0)

None.
