---
name: ws-client-iosapp
description: Repo knowledge for the Windscribe iOS/tvOS app (GitLab `ws/client/iosapp`). Use when working there on the VPN/NetworkExtension lifecycle (PacketTunnel, WireGuardTunnel), WSNet API integration, StoreKit billing, logging/FileLogger, CI/release and build numbers, or crash triage. Holds branch routing, composition facts, verification gates and an index of `references/` files to read on demand.
---

# ws/client/iosapp

Architecture, style, source ordering, minimal-change, command-routing, copy and MR-etiquette rules live in
`.claude/skills/windscribe-neo-architecture/SKILL.md`; load it too and don't restate it here.

## Scope

- GitLab project `ws/client/iosapp` (iOS, tvOS, PacketTunnel, WireGuardTunnel, AppIntents, SiriIntents,
  HomeWidget). Default branch `main`; Project Neo work lives on `neo-5.0`.
- Don't route work to the legacy iOS project unless the requester names it.
- GitLab access is `glab api <path>`. Never curl with a token header.
- Never expose auth hashes, VPN keys/configs, StoreKit receipts/transactions, Keychain values,
  device/customer identifiers, signing profiles or private logs.

## Mandatory live-source sequence

1. Verify the live issue/MR, exact branch and head SHA, and current CI. Check `remote.origin.fetch`: some
   clones track only `main`, so `git fetch origin neo-5.0` updates only `FETCH_HEAD`. Fetch
   `+refs/heads/neo-5.0:refs/remotes/origin/neo-5.0` explicitly and compare the SHA with
   `glab api projects/:id/repository/branches/neo-5.0` (or `git ls-remote`) before branching.
2. Read the branch's `AGENTS.md`/`CLAUDE.md` and `README.md`.
3. Neo work: `docs/PROJECT_NEO.md`, `docs/neo/DECISIONS.md`, `docs/neo/STATE.md` bottom-up, the roadmap,
   then the per-issue plan. Plans can be stale; source wins.
4. Trace UI → view model → manager/repository → storage/keychain/API → Network Extension/WSNet/system.
5. After rebasing onto a migration-heavy `main`, re-run that trace across legacy `Modules/Preferences/`
   and Neo `Features/` (`references/legacy-neo-rebase-collisions.md`).
6. Repo code, docs, CI and device state beat any note in this skill.

Crash diagnostics: don't add or recommend backend crash/metrics/breadcrumb collection. Logs are local
and only the user chooses to share them. For rare field-only crashes use Apple crash incidence, exact
shipped-source comparison, system-binary analysis and bounded fixes
(`references/ios-crash-clustering-and-logger-io.md`). Don't add `os.Logger`/phase markers "for a future
reproduction" unless you can name who reads them and how (device console/sysdiagnose); Organizer crash
reports don't include unified logs.

## Branch routing

- Ordinary production defects target `main`, even when acceptance criteria mention Neo parity. Neo
  inherits shared fixes through the `main → neo-5.0` forward merge.
- Target `neo-5.0` only for Neo-only or irreversible-forward scope (ND-001): raised deployment floors,
  deleting/replacing current-release paths, code that can't ship from `main`.
- Don't pick a target by keyword ("legacy and Neo", `ConnectionStatus.error`, a `Features/**` consumer).
  State and verify the target before creating the branch/MR. Cross-branch intake and wrong-target repair:
  `references/neo-cross-branch-mr-intake.md`.
- One Neo branch (ND-019): iOS, iPadOS and tvOS Neo work all target `neo-5.0`. `neo-4.0` was deleted
  (tag `archive/neo-4.0` keeps its last commit). Forward-merge MRs are squashed; follow ND-019 for the
  title and the merge-base lookup. Keep intentional Neo deletions and port incoming behaviour to the
  surviving path: `references/neo-post-swinject-forward-merge-conflicts.md`,
  `references/neo-forward-merge-build-repair.md`.
- Squash-merged series: the old source SHA won't be an ancestor of the target. Check the previous MR's
  `squash_commit_sha` against the fetched target and branch from the target.

## Release logging invariant

- Non-`DEBUG` builds never persist debug-level records from any source, including structured payloads
  from the WSNet logger callback.
- Gate WSNet verbose generation with `Env.isDebug`, not `Env.isInternal` (internal TestFlight builds are
  still non-`DEBUG`).
- Re-check the level at `FileLogger.logWSNet` (structured callbacks bypass the `logD` compile-time guard):
  one `#if !DEBUG` early return before the shared write; in the legacy decode path, right after
  successful structured decode. Malformed input keeps the `.info` fallback.
- A bounded writer queue is not a substitute for filtering.
- Keep `flushImmediately`: tunnel lifecycle/error call sites may terminate the extension right after
  logging. Remove it only once those sites have another awaited flush.
- Verify release behaviour from the exact deploy ref and effective `xcodebuild` arguments, not the scheme
  name. Normalize namespaced refs (`iosapp/release-branch-3.14.1` doesn't `start_with?("release-")`).
  Confirm `WS_INTERNAL_FLAG`/icon overrides in the job trace.
- If `main` ships the legacy logger and a replacement is in another MR, protect `main` in a focused MR and
  apply the same boundary to the replacement independently.

Segmented storage, retention windows, export and the Darwin `Data.startIndex` pitfall:
`references/filelogger-segmented-storage.md`.

## Composition (verify on the live branch)

On `origin/neo-5.0`, root ownership and service placement are in `AGENTS.md` › Dependency injection —
manual composition (ND-015, ND-016). Details the docs don't have:

- tvOS: `WindscribeTV/Composition/TVCompositionRoot.swift` owns its own instances of the same shared
  scope types.
- UI construction goes through typed factories (`HostingControllerFactory`) and SwiftUI capabilities
  (`NeoEnvironmentCapabilities`, `IOSCompositionRoot+Environment.swift`, `NavigationCapabilities`).
- Real late-bound cycles each get one documented provider under `App/Composition/Providers/`
  (`UserScopeSessionManagerProvider`, `UserScopeVPNManagerProvider`,
  `ReceiptVerificationServiceProvider`), named after the dependency they return, never `resolve()`.
- Process services (StoreKit listener, WSNet bootstrap, preferences, logger) live in `CoreGraph`; if
  `UserScope` receives `CoreGraph`, don't also pass its properties separately. Don't add same-lifetime
  sub-graphs, pass-through bundles or current-scope mirrors.
- Closures stored by root-owned capabilities that read `userScope` must follow replacement: capture the
  root `[unowned self]` only with a proven lifetime, otherwise `weak` plus explicit failure.

**Swinject is fully retired on `neo-5.0`; `origin/main` still uses it** (`Assembler`, `AppModules`).
Don't port Swinject code forward or reintroduce a resolver. Placement and cycle rules:
`references/neo-composition-ownership-simplification.md`; lessons: `references/neo-composition-lessons.md`;
tvOS/extension roots: `references/neo-target-local-composition-roots.md`.

Persistence: `LocalDatabaseFactory` (in `UserScope.swift`) migrates Realm → GRDB and falls back to Realm
for the session if migration doesn't verify. New fields go on the GRDB side with a GRDB migration; make
the Realm → GRDB migrator tolerate legacy rows with a safe default instead of extending the Realm object.
Realm is still a writer when the fallback runs, so check before dropping a field
(`references/storage-grdb-locations.md`).

Managers and repositories never own windows, view construction or navigation: they publish state/events
and each host adapts them at its composition boundary.

## Keep the VPN connection path simple (repo specifics)

- Saved Wi-Fi transitions (one-time overrides, preferred protocols, Auto order, auto-secure):
  `references/wifi-network-protocol-transition-ordering.md`. `ProtocolManager` owns selection priority and
  one-off provenance; the connection layer only executes keep/disconnect/reconnect. Never treat populated
  preferred-protocol fields as enabled without `preferredProtocolStatus`.
- Typed failures: existing actions outrank new copy. Invalid session → logout; account limits → upgrade
  flow; no network → existing alert; protocol/DNS/backend/timeout/unknown → automatic failover and the
  protocol-switch UI. The error owner is `ConnectionViewModel.handleErrors` on `main` and
  `ConnectionOrchestrator.handleErrors` on `neo-5.0`; also check `SessionManager` and
  `ProtocolManager.onProtocolFail()`. Put the action in the live owner and update the iOS and tvOS
  composition roots/factories plus direct constructors when you add a dependency.
- Read failure evidence (provider IPC, `fetchLastDisconnectError`) before tunnel/profile teardown;
  cleanup erases it. Full lifecycle: `references/vpn-failure-classification-recovery-ui-lifecycle.md`.
- A server-side WireGuard LAN-IP collision has no collision-specific iOS handling; it surfaces as
  `.connectionTimeout` or `.connectivityTestFailed`. For an ordinary user-initiated, unpinned connection,
  iOS records the failed hostname and retries the same protocol once in the same location excluding it
  (shipped in `v3.10.1`). Trace forced/pinned and non-`.user` failover separately.
- WStunnel/Stealth selection vs status mismatch: cached host-side profile metadata isn't proof of the
  running transport (`references/openvpn-switch-stale-manager-diagnostics.md`).

## Working a branch or MR a human created

Repo/GitLab specifics beyond the architecture skill's MR etiquette:

- Treat their commit as the starting point to correct. Find the MR by source branch before concluding
  none exists: `glab api "projects/:id/merge_requests?source_branch=<branch>&state=all"`.
- Reviewing an uncommitted worktree: capture branch, HEAD, status, full diff and `git diff --check` at
  intake; if something else changes it mid-review, hydrate the delta and disclose it.
- Before any follow-up push, re-read MR state. If it merged and the source branch was deleted, don't push
  the old branch name: rebase/cherry-pick onto the fetched target, require
  `git merge-base --is-ancestor origin/<target> HEAD`, and check `git diff --stat origin/<target>...HEAD`
  (a two-dot diff can look clean after a squash while the MR diff replays the series).
- MR creation is committed once the POST returns. Before retrying a failed creation, query by
  source/target branch and continue with the existing IID.
- Comments left "on the commit" during MR review land in MR discussions with a `position`
  (`new_path`/`new_line`/`head_sha`); `repository/commits/<sha>/comments` can be empty. Read
  `merge_requests/<iid>/discussions?per_page=100` (page through). If a reviewer says comments exist but
  you see none, list `merge_requests/<iid>/notes?per_page=100&order_by=created_at&sort=desc`, then re-fetch
  those discussions.
- "A reviewer left comments and will check later" means: implement now, reply per thread with the commit, leave
  threads open, and (when the requester asks for the push) get fresh exact-head CI.
- Splitting a design doc out of a code MR, force-with-lease, opening/closing/superseding MRs: only when
  the requester asks.

## Ownership boundaries

- iOS/tvOS UI, storage, managers, extensions, app lifecycle: this repo.
- WSNet API implementation and wire keys: WSNet source plus the backend.
- Backend account/billing/config contracts: the backend, outside this repo.
- Product parity with Android/Desktop: `references/cross-platform-product-contracts.md`.

## Verification

Local first (Xcode, simulators and fastlane):

- Build the affected schemes (`Windscribe-Debug`, `WindscribeTV-Debug`, extensions they touch) with Xcode
  or `xcodebuild`, and run the affected suites (`fastlane test`, or `xcodebuild test -scheme
  WindscribeTests -only-testing:...`). CI runs `fastlane test` on `iPhone 17 Pro (26.5)` with the Xcode
  pinned by `XCODE_VERSION` in `.gitlab-ci.yml` (`main` 26.6, `neo-5.0` 27.2 RC on 2026-12-02). Read
  `.gitlab-ci.yml`/`fastlane/Fastfile` for current values.
- Test plans and device rules: `docs/testing/README.md`.
- Simulators can't run Network Extensions. VPN/tunnel/on-demand claims need a physical device and system
  logs; ask the device's owner first.

Before pushing:

- **Conformer sweep**: any protocol change → search production and `WindscribeTests/Mocks/**` for
  `: ProtocolName` across all targets. Green iOS/tvOS builds don't prove it; `UnitTest` can still fail on
  a stale mock. iOS-only requirements on shared protocols get `#if os(iOS)`.
- **Target-membership sweep**: `project.pbxproj` has no synchronized groups; every new or moved file must
  be in the right `PBXSourcesBuildPhase` for each target. For a view model shared with tvOS, check
  transitive membership of every constructor protocol, adapter and model (e.g. `ServerProviding` shared
  while `FavouritesProviding` is iOS-only). Use the `xcode-project-file-edits` skill and
  `references/xcode-target-membership-and-test-registration.md`.

Exact-head CI (MR pipelines only; `.on_mr` rules):

- Gates are `LintCheck`, `UnitTest`, `Build-iOS`, `Build-tvOS`. They don't run on branch pushes without
  an MR; deploy lanes don't prove them.
- A pushed branch with no MR: say the gates haven't run; the evidence is `git diff origin/main...origin/<branch>`
  plus `git rev-list --left-right --count`.
- Poll gently (~60 s), honour `Retry-After` on 429/5xx, and compare the pipeline SHA with the live MR head
  before reporting. Use the newest job attempt; GitLab keeps old failed attempts under the same name.
- Red `UnitTest` after a same-SHA retry fails on different unrelated tests: stop retrying and report the
  unstable gate. Attribution and timeouts: `references/testing-ci-release.md`,
  `references/native-ci-reading.md`.

CI job → build: the build number is `CI_PIPELINE_IID` (`fastlane/Fastfile`). Map a TestFlight build to
its commit (details: `references/testing-ci-release.md`, "Mapping a build number to a commit"):

```sh
glab api "projects/ws%2Fclient%2Fiosapp/pipelines?per_page=100" --paginate \
  | jq '.[] | select(.iid == <BUILD>) | {id, iid, sha, ref}'
```

## References

Read on demand from `references/`:

- `anti-censorship-cross-platform-ui-parity.md`: Protocol Tweaks parity with Android/Desktop, Auto/Enabled/Disabled migration.
- `anti-censorship-manual-override-persistence.md`: presets/toggles overwritten after relaunch or session refresh.
- `api-wsnet-contracts.md`: APIManager/WSNet wrapper contracts and endpoint families.
- `apple-docc-api-availability-verification.md`: verify Apple API availability from DocC JSON.
- `architecture-project-neo-tvos.md`: Neo architecture and tvOS shape.
- `billing-storekit.md`: StoreKit 1/2 purchase, receipt and restore flows.
- `connection-characterization-synchronization.md`: flaky connection-characterization timing tests.
- `connection-latency-scheduling.md`: latency/ping scheduling.
- `connection-traffic-widget-session-lifecycle.md`: speed/transfer widget session vs per-tunnel baseline.
- `core-flow-matrix-audits.md`: exhaustive iOS/tvOS flow matrix audits.
- `cross-platform-product-contracts.md`: product parity with Android/Desktop.
- `filelogger-segmented-storage.md`: FileLogger segments, retention, export (canonical logger reference).
- `hosted-settings-sheet-tests.md`: hosted Settings sheet tests and CI noise.
- `ios-crash-clustering-and-logger-io.md`: cluster Organizer/TestFlight crashes; shipped vs current source.
- `ipados-scene-geometry-main-thread-triage.md`: main-thread stall vs stale iPadOS scene geometry.
- `legacy-neo-rebase-collisions.md`: legacy Preferences vs Neo Features after rebases.
- `lifecycle-diagnostics-energy.md`: lifecycle diagnostics and energy.
- `native-ci-reading.md`: reading native CI results, timeouts, test-design advice for async tests.
- `native-swiftui-cell-accessibility-tests.md`: hosted SwiftUI cell/AX tests, UIAlertController tests, pixel checks.
- `neo-composition-lessons.md`: weak backlinks, inert defaults, `unowned` crash signature, PBX paths, Sendable.
- `neo-composition-ownership-simplification.md`: CoreGraph/UserScope placement, cycles, providers.
- `neo-cross-branch-mr-intake.md`: branch target choice and wrong-target MR repair.
- `neo-forward-merge-build-repair.md`: compile repair after a `main → neo-5.0` forward merge, exact-head CI.
- `neo-inert-environment-defaults.md`: inert `@Entry` defaults for previews/tests.
- `neo-plan-document-authoring.md`: writing `docs/neo/plans/M<N>-*.md` from frames/prototypes.
- `neo-post-swinject-forward-merge-conflicts.md`: forward merges where Neo deleted the legacy side.
- `neo-swiftui-continuous-animation-planning.md`: Canvas/TimelineView motion, Metal gates, Reduce Motion.
- `neo-swiftui-list-construction.md`: SwiftUI location list cells, ForEach identity, reordering gestures.
- `neo-target-local-composition-roots.md`: tvOS/AppIntents/widget/tunnel process roots.
- `network-change-protocol-switches.md`: protocol switches on network change.
- `networkextension-port-space-exhaustion.md`: `EXC_RESOURCE / PORT_SPACE` on `ne_session` queue.
- `openvpn-anti-censorship-capability-gap-triage.md`: Anti-Censorship config vs bundled OpenVPN capability.
- `openvpn-switch-stale-manager-diagnostics.md`: WStunnel/Stealth selection vs running transport.
- `packettunnel-pkservice-cross-release-triage.md`: PacketTunnel PKService `SIGABRT` across releases.
- `plan-upgrade-horizontal-overflow.md`: upgrade screen clipping.
- `public-wifi-post-connect-vpn-failures.md`: connected-but-unusable tunnels on hotspots.
- `realm-on-disk-migration-tests.md`: on-disk Realm fixtures for migration tests.
- `runtime-tls-bypass-triage.md`: TLS interception vs block pages, ignore-SSL retries.
- `serverlist-v2-force-disconnect.md`: `fd=1` drain semantics and reconnects.
- `session-install-migration-startup.md`: fresh install/reinstall state, Keychain vs UserDefaults.
- `settings-avatar-snapshot.md`: Settings avatar snapshot.
- `storage-grdb-locations.md`: GRDB stores and locations.
- `testing-ci-release.md`: MR gates, red `UnitTest` attribution, build number → commit.
- `testing-ci-release-mergeback.md`: release merge-back.
- `traffic-widget-native-geometry.md`: traffic widget typography/geometry checks.
- `traffic-widget-presentation-validation.md`: traffic widget presentation validation.
- `tvos-flag-asset-resolution.md`: low-resolution tvOS flags.
- `tvos-location-list-lifecycle.md`: legacy tvOS location tabs and favourites rows.
- `ui-localization-navigation.md`: localization scope, reactive UIKit localization, frozen logout UI, Figma assets/fonts.
- `view-log-structured-rendering.md`: View Logs field colouring.
- `vpn-failure-classification-recovery-ui-lifecycle.md`: failure evidence, classification, recovery UI.
- `vpn-networkextension-policy.md`: on-demand policy, resolvers, first-profile races, XPC triage.
- `vpn-profile-logout-permission-prompts.md`: logout opening the VPN permission sheet.
- `wifi-network-protocol-transition-ordering.md`: Wi-Fi transition protocol ordering.
- `wireguard-credential-reset-divergence.md`: WireGuard credential reset failures, pre-ready invariants.
- `wireguard-user-status-baseline-sleep-wake.md`: false `userStatusChanged` disconnects after sleep/wake.
- `xcode-target-membership-and-test-registration.md`: per-target membership, registering test files.
