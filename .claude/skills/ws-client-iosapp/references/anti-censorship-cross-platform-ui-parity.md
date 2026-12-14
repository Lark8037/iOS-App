# Anti-Censorship cross-platform UI parity

Use when iOS Anti-Censorship controls are being renamed or changed to match Android/Desktop. Re-fetch every default branch before acting; labels, modes, presets, and persistence semantics are mutable product behavior.

## Current parity contract to verify live

At the 2026-08-12 source check:

- The Android client used a **Protocol Tweaks** dropdown with **Auto / Enabled / Disabled**. **Configuration** appeared only for Enabled. Auto applied an API/session-recommended Amnezia configuration when available and otherwise left protocol tweaks inactive.
- The Desktop client used the same three modes, defaulted to Auto, and exposed **Amnezia Config** only for Enabled.
- iOS still titled the row **Circumvent Censorship**, rendered a boolean toggle, and modeled the state as `useProtocolTweaks: Bool`; its preset selector appeared only while enabled.

Do not reduce parity to copy. The three-state control carries behavior that a boolean cannot represent explicitly:

- **Auto:** session recommendation owns effective enablement/preset selection.
- **Enabled:** the user's selected preset owns behavior and the preset selector is visible.
- **Disabled:** protocol tweaks remain off and the preset selector is hidden.

New users should follow the live cross-platform default. Reverify before asserting that this remains Auto.

## Behavior gaps to check before implementing

A dropdown-only patch is insufficient while iOS persists only `circumventCensorship: Bool`. Add a durable mode and derive the existing effective boolean from that mode plus the current valid session recommendation.

At the 2026-08-13 source check:

- iOS auto-enabled when a non-empty session preset arrived, but a later empty recommendation only cleared the in-memory session key; it did not disable a previously auto-enabled state. Auto must become inactive when the current recommendation is empty or invalid.
- Android's effective check treated any non-empty `amneziaWgConfigId` as enabled even when the ID was absent from the downloaded presets. Follow the product contract (a matching/valid recommendation), not that edge-case bug.
- Android exposed **Large TLS** separately. iOS had no separate control and reused the censorship boolean for WireGuard/OpenVPN/proxy behavior and WSNet API extra-TLS initialization. Keep Large TLS out of a Protocol Tweaks-only ticket unless whole-screen parity is explicitly requested, but trace this coupling so a new mode does not silently change it.
- The active `AntiCensorshipScreenViewModel` and the older registered `AntiCensorshipOptionsViewModelImpl` shared `AntiCensorshipOptionsEntryType`; changing the entry shape requires both compile paths to be updated or the dead path to be removed deliberately.
- iOS already localized generic **Auto / Enabled / Disabled** values, but did not have a localized **Protocol Tweaks** title. Do not copy Android's hard-coded mode labels.

## Source map

### iOS

- `Windscribe/Features/Connection/AntiCensorship/AntiCensorshipScreenViewModel.swift`
- `Windscribe/Modules/Preferences/Connection/Anti Censorship/ViewModels/AntiCensorshipOptionsViewModel.swift`
- `Windscribe/Modules/Preferences/Connection/Anti Censorship/Models/AntiCensorshipOptionsEntryType.swift`
- `Windscribe/Repository/AntiCensorship/AntiCensorshipRepository.swift`
- `Windscribe/Repository/User/UserSessionRepository.swift`
- `Windscribe/Services/Protocols/Connection/AntiCensorshipManaging.swift`
- `Windscribe/Data/Preferences/Preferences.swift`
- `Windscribe/Data/Preferences/PreferencesImpl.swift`
- `Windscribe/Data/Preferences/SharedKeys.swift`
- `Windscribe/Dependencies/CoreModule.swift` (`main`) / `Windscribe/App/Composition/CoreGraph.swift` (`neo-5.0`) — existing WSNet extra-TLS coupling
- `WireGuardTunnel/Custom/WgCredentials.swift`
- `PacketTunnel/PacketTunnelProvider.swift`
- `WindscribeTests/Features/AntiCensorshipScreenViewModelTests.swift`
- `WindscribeTests/Repository/AntiCensorshipRepositoryTests.swift`

The legacy `Modules/Preferences/.../Anti Censorship` path exists only on `main`. Trace both the current SwiftUI/Neo surface and any still-active legacy Preferences surface. Do not silently include tvOS; verify its separate UI and file a companion scope only when requested.

### Android comparison

- `mobile/src/main/java/com/windscribe/mobile/ui/preferences/anticensorship/AntiCensorshipViewModel.kt`
- `mobile/src/main/java/com/windscribe/mobile/ui/preferences/anticensorship/AntiCensorshipScreen.kt`
- `base/src/main/java/com/windscribe/vpn/apppreference/PreferencesHelper.kt`
- `base/src/main/java/com/windscribe/vpn/apppreference/DataStorePreferenceHelper.kt`
- `base/src/main/java/com/windscribe/vpn/apppreference/PreferencesKeyConstants.kt`
- `base/src/main/java/com/windscribe/vpn/repository/UserRepository.kt`
- `base/src/main/java/com/windscribe/vpn/repository/UnblockWgParamsRepository.kt`
- `base/src/main/java/com/windscribe/vpn/backend/utils/VPNProfileCreator.kt`
- `docs/features/ANTI_CENSORSHIP.md`

### Desktop comparison

- `src/client/frontend/gui/preferenceswindow/anticensorshipwindow/protocoltweaksgroup.cpp`
- `src/client/frontend/gui/preferenceswindow/anticensorshipwindow/anticensorshipwindowitem.cpp`
- `src/client/client-common/types/enums.h`
- `src/client/client-common/types/enums.cpp`
- `src/client/client-common/wssettings/keys.cpp`

## Legacy-state migration

A three-state iOS model must migrate the existing boolean plus the persisted “manually configured” flag without changing user intent. A compatibility-preserving mapping is:

- never manually configured → Auto;
- manually configured + enabled boolean → Enabled;
- manually configured + disabled boolean → Disabled.

Preserve the selected preset for manually enabled users. Session bootstrap/refresh must not overwrite a manual Enabled/Disabled choice. Keep this migration covered together with cold-launch persistence; a UI-only dropdown that still stores one boolean recreates the ambiguity.

The manual-ownership flag was introduced after older releases had already persisted the same boolean from both user actions and automatic session selection. For pre-flag installations, those two histories are not recoverable from stored state. State this limitation plainly; the only deterministic mapping available is flag absent/false → Auto and flag true + boolean → Enabled/Disabled. Do not invent heuristics from the presence of a saved preset because automatic selection also persists one.

## Minimal iOS implementation seam

Keep this change narrow while still making the three modes real:

1. Persist the mode separately through `SharedKeys` / `Preferences`; keep `circumventCensorship` as the derived effective state consumed by existing WireGuard/OpenVPN/proxy paths.
2. In Auto, enable only when the current session ID matches a currently loaded preset. Empty **and unknown** IDs disable effective tweaks. Re-evaluate after preset refresh so a recommendation that becomes valid can activate.
3. In Enabled, restore the persisted user-selected preset when it still exists, otherwise use the first available preset. Session refreshes must not replace this manual selection.
4. In Disabled, keep effective tweaks off and hide Configuration while retaining the saved preset for a later Enabled selection.
5. When changing `AntiCensorshipOptionsEntryType` from a primary toggle to a dropdown, route `.multiple` actions by `parentId`: the primary entry changes mode; the `wgUnlockMenu` secondary entry changes preset. Otherwise both dropdowns are indistinguishable to the shared handler.
6. Update both `Features/Connection/AntiCensorship/AntiCensorshipScreenViewModel.swift` and the older still-registered `Modules/Preferences/.../AntiCensorshipOptionsViewModel.swift`; they share the entry type and both must compile even though the former is the active route.
7. Add `Protocol Tweaks` through `TextsAsset` and every supported iOS localization. Android's `protocol_tweaks` strings are an appropriate translation source, but retain iOS key structure and fallback behavior.

Focused tests should cover all three persisted modes, all three legacy migration outcomes, valid→changed→empty→unknown session recommendations, repository recreation for relaunch, manual preset preservation, the primary dropdown options, and Configuration visibility only in Enabled.

Do not expand a Protocol Tweaks ticket into full-screen parity by silently adding Android's separate Large TLS control. Preserve the existing boundary unless Large TLS is explicitly in scope.

## Issue-filing checklist

File or edit parity tickets only when the requester asks. Include:

1. exact current iOS control/state model;
2. Android and Desktop mode labels, default, effective Auto behavior, and conditional preset visibility;
3. legacy-state migration requirements;
4. localization scope;
5. behavior tests for all modes, session recommendation changes, relaunch persistence, and migration;
6. source refs/paths rather than screenshots alone.

Search all-state issues for `Anti-Censorship`, `Protocol Tweaks`, `Circumvent Censorship`, and distinctive UI terms. A preset-persistence ticket is related but not a duplicate of a control-model parity ticket.