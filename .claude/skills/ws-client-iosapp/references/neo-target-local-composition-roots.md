# Project Neo target-local composition roots

On `neo-5.0` every executable owns its own manual root: `IOSCompositionRoot` (iOS app), `WindscribeTV/Composition/TVCompositionRoot.swift`, `AppIntents/AppIntentsCompositionRoot.swift`, `HomeWidget/HomeWidgetCompositionRoot.swift`, `PacketTunnel/PacketTunnelCompositionRoot.swift`, and `WireGuardTunnel/WireGuardTunnelCompositionRoot.swift`. `main` still uses Swinject (`CoreModule`, `Container(isExt:)`, `Assembler`). The nib, storyboard and UIKit router notes below apply to `main`'s legacy tvOS; `neo-5.0` tvOS is SwiftUI under `WindscribeTV/Features/`. Use this reference when changing what a root constructs, porting a `main` registration change into a Neo root, or reviewing target membership of shared composition files.

## Trace the whole process boundary

Inventory, by target:

- executable entry point and scene/provider lifecycle;
- what the root constructs and in which order (initializer side effects matter);
- the target's complete `PBXSourcesBuildPhase` list, including shared `Windscribe/**` files outside the executable directory;
- logout/reset/relogin path;
- UIKit/storyboard/nib factories, routers, runtime arguments, focus/presentation behavior;
- hidden service location in views, cells, model enums, and static helpers;
- source membership for every shared protocol/adapter reused by the target.

Derive the compiled source surface from `PBXSourcesBuildPhase`, not from a directory search: a shared extension compiled into the target can still reference something the target doesn't have.

## Root shape

1. **Process root** owns core identities, process listeners, window/provider objects, and the current user-scope reference.
2. **Replaceable user scope** owns authenticated repositories/managers/subscriptions and exposes teardown before replacement.
3. **Typed UI factory** builds transient controllers, routers, view models, nibs, and storyboard scenes.

A process-stable UI factory must not cache account services; it reads the root's current user scope at construction time so logout/relogin cannot retain stale identities.

Logout order: dismiss/detach authenticated UI, prepare the old user scope, build and publish the replacement, rebind process providers, then construct Welcome. Keep process identities stable and prove the account identities change.

## Explicit seams instead of resolvers

Never add a generic resolver or process-global typed registry to bridge awkward call sites. Prefer:

- router gets a typed UI factory and window provider;
- window setup gets Main/Welcome factories;
- scene/app delegates get the composition root;
- a nib/table cell receives a dependency aggregate from the owning controller before binding (after `dequeueReusableCell`, which is after `awakeFromNib`);
- model enums take the current session/value as a function parameter instead of a computed property that looks something up;
- a controller needing a later screen gets a typed screen factory closure.

Preserve storyboard identifiers, nib names, transient frequency, router presentation order, focus delegates, runtime route parameters, and weak ownership.

When a shared utility needs a dependency one platform lacks, preserve the other platform's behavior behind a narrow `#if os(...)` guard and give the target an explicit input or behavior-preserving local fallback. Rebuild both platforms after changing a shared file.

A typed UIKit factory is main-actor-owned. Put `@MainActor` on the router/application-boundary protocol so conforming routes, controller construction, window access, and factory calls share one isolation contract; don't scatter actor hops. View-model/popup protocols that store a router and expose synchronous UI actions must also be main-actor. Closures that mutate the root need explicit `self` capture.

## AppIntents and HomeWidget

AppIntent implementations compile into both the host app and `HomeWidgetExtension`; the widget timeline provider is extension-only. Verify live PBX membership before assuming target layout. Each surface gets its smallest root: AppIntents needs roughly logger → keychain → app-group preferences, one-time WSNet initialization, server/bridge APIs, localization, and API response handling; the widget timeline root needs logger → keychain → app-group preferences plus localization and must not initialize WSNet/API services it never uses. A process-static root is process-local even when the same source compiles into two binaries.

## PacketTunnel root

Effective chain: logger → keychain → app-group preferences, one-time WSNet bootstrap, DNS settings manager, API response utility, WSNet server API. Keep the root lazy so WSNet and filesystem/keychain work don't move into extension object creation. Copy the WSNet bootstrap exactly when porting from `main`: language/platform/version/device identity, persistent settings, logger callback, DNS resolver defaults, connectivity/VPN state, TLS-padding preference, country override. OpenVPN adapter lifecycle, custom DNS mutation, local-proxy startup/teardown, control-plane health checks, widget refresh, credential cancellation, and app-group IPC stay in the provider; the root supplies identities only.

## WireGuardTunnel root

One identity each for logger → keychain → app-group preferences, `WgCredentials` built from those same three objects (a second keychain/preferences instance subtly differs), one-time WSNet bootstrap, DNS settings manager, API response utility, WSNet server API, and localization. Keep it lazy, but note localization setup reading the logger can intentionally force it during provider init. WireGuard/AmneziaWG startup, key/config reload, DNS mutation, runtime-config IPC, control-plane checks, wake/sleep, and widget refresh stay in the provider.

When porting a `main` change from `Container(isExt:)`/`CoreModule`, read the live initializer: registrations such as `WireguardAPIManager`, `WireguardIPManager`, `WireguardConfigRepository`, and `FileDatabase` may be lazy and never resolved by the tunnel. Construct only what the provider actually uses.

## Verification

- Build every affected scheme locally (`Windscribe-Debug`, `WindscribeTV-Debug`; extensions build with the app) and run `fastlane test`.
- Assert positive membership and real on-disk paths for new/shared files and negative membership for removed ones (`xcode-project-file-edits` skill, `pbx_audit.py`).
- Prefer focused identity/reset tests; don't initialize broad process state inside parallel suites.
- If the executable has no importable test target, combine membership proof, local builds, and a physical-device smoke matrix (ask the device's owner first): OpenVPN/IKEv2/WireGuard/AmneziaWG connect/reconnect/disconnect, existing/missing keychain key, IPv4/IPv6, custom DNS, proxy, cancellation, widget refresh. Simulators cannot run Network Extensions.
- Then exact-head `LintCheck`, `UnitTest`, `Build-iOS`, `Build-tvOS`. Read CI failures from the first real `❌`/compiler location; see `native-ci-reading.md` for flaky-retry discipline.

## Editing pitfalls

- No filesystem-synchronized groups: adding a file on disk is insufficient.
- Project parse plus source-phase membership doesn't prove a reference resolves on disk. `xcodeproj` can create a virtual `PBXGroup` (`name = Composition`, no `path`); children then resolve under the parent directory and CI reports missing build inputs. Check `PBXFileReference#real_path` exists for every new reference; set the group's relative `path` when it mirrors a real subdirectory.
- `xcodeproj` round-trips can normalize unrelated project text; restore and make minimal PBX edits instead.
- Fuzzy patches can replace a superclass or conformance list near the matched declaration; re-read every modified declaration and constructor before committing.
- Swift imports are file-scoped; when porting from `main`, drop any `import Swinject` that comes along.
