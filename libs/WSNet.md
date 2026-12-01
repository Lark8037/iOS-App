# Vendored WSNet

- Build: **1.5.48 + 6 commits** (`1.5.48-6-g3e58481`), a branch build, **not a tagged release**. It is the wsnet `feature/passkey-auth` branch ([wsnet!69](https://gitlab.int.windscribe.com/ws/client/client-libs/wsnet/-/merge_requests/69)): release 1.5.48 plus the passkey calls on ServerAPI and ApiResourcesManager. Replace it with the first tagged release after 1.5.48 that contains those calls before this ships.
- Source: [`3e584811b0758425f3e2426d32acb631b5de56af`](https://gitlab.int.windscribe.com/ws/client/client-libs/wsnet/-/tree/3e584811b0758425f3e2426d32acb631b5de56af).
- Producer: [pipeline 397367](https://gitlab.int.windscribe.com/ws/client/client-libs/wsnet/-/pipelines/397367), [Apple build job 2046470](https://gitlab.int.windscribe.com/ws/client/client-libs/wsnet/-/jobs/2046470).
- Artifact path: `tools/build/WSNet.xcframework.zip` (CI artifacts expire; the complete framework is vendored here).
- ZIP SHA-256: `48e354d7bac6491cd960bc68a0187282727a5dc69411f28053ba433a1801986d`.
- Coming from the 1.5.44 that `main` vendors, this also brings in everything released in 1.5.45 to 1.5.48: BridgeAPI request pacing and layer 7 redirects, the overridden-API-domain retry fix, `residentialData`, the bridge-only tunnel test (1.5.46); ApiResourcesManager fetching residential data itself, with `isResidentialDataAvailable()` and `residentialData()` (1.5.47); ServerAPI `ipLookup(ip)` (1.5.48). The app does not call the new methods, and it does not use ApiResourcesManager; the changed internals apply to the existing calls. Against the previous branch build (1.5.46 + 4), the Obj-C headers only gain those three methods: nothing the app uses was removed or changed.
- Includes the CA bundle replacement for [wsnet#43](https://gitlab.int.windscribe.com/ws/client/client-libs/wsnet/-/work_items/43) (Mozilla bundle as of 2026-10-20, without the compromised `Comodo AAA Services root`).

The XCFramework contains arm64 iOS/tvOS device and simulator slices, with matching dSYMs. Update the complete artifact, not individual headers or binaries.

Connection validation uses `WSNet.tunnelTest().start(isBridgeAllowed:callback:)`; the callback returns success, IPv4 and IPv6, not ServerAPI status/JSON. Set the selected inventory node ID on BridgeAPI for every Windscribe protocol. Static/custom profiles and restored pre-upgrade connections without a saved inventory ID use 0 (no persisted token identity). Custom profiles disable the bridge leg of the test. Hostnames remain separate for configuration and IP pinning.
