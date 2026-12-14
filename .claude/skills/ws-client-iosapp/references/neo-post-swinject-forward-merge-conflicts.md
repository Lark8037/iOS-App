# Post-Swinject main → Neo forward-merge conflict repair

Use this when `main` (still Swinject-based) modifies files that `neo-5.0` (Swinject retired) deleted, especially legacy `Dependencies/AppModules/**`, `Modules/**` UI, or `project.pbxproj` entries. The goal is to preserve incoming behavior without restoring retired construction or UI paths.

## Freeze the three-way evidence first

A shared merge worktree can change while it is being reviewed. Before interpreting a modify/delete conflict, capture:

```bash
git rev-parse HEAD MERGE_HEAD
git diff --name-status --diff-filter=U
git ls-files -u
git diff --no-ext-diff --unified=80 :1:path/to/file.swift :3:path/to/file.swift
```

For a delete/modify conflict, stage 1 is the merge base, stage 2 may be absent because Neo deleted the file, and stage 3 is `main`'s modified file. Re-read `git status`, `git ls-files -u`, conflict markers, and the affected surviving files before final reporting; another process may have resolved the worktree after intake. Report the immutable stage evidence separately from the current worktree state.

## Forward-merge MR convention (ND-019)

GitLab squashes every MR, so a forward merge lands as one commit. Title the MR `Forward-merge main @ <sha9> into neo-5.0`. Find the last merged base with `git log --grep='Forward-merge main @' -1 origin/neo-5.0` and pass it explicitly (`git merge-tree --merge-base=<sha>`, or a three-way merge against that base). Start the branch at the live `origin/neo-5.0` and fetch both refs again before committing. Push and open the MR only when the requester asks.

## Account for squash ancestry

When the target already received the incoming line through a squash, the Git merge base predates behavior both branches contain. Establish the last semantically integrated baseline from history, then compare baseline → incoming head to identify the genuinely new delta. Preserve neo-5.0 Home, scene activation, session maintenance, traffic sampling/teardown, and scope-aware factories rather than accepting older lifecycle bodies from add/add conflicts. Inspect clean auto-merges too: obsolete factories can be added without a conflict, and reordered declarations/callbacks can be silently duplicated. Keep intentional neo-5.0 deletions and port only the verified new delta.

## Decide deletion before porting behavior

For each modify/delete conflict:

1. Prove why Neo deleted the file from current architecture docs, state log, history, and live callers.
2. Diff base → incoming to isolate the actual behavior change; do not reason from the full incoming file.
3. Find the current production owner by behavior and route, not merely by type name:
   - legacy `Modules/**` view/view model → surviving `Features/**` screen/view model;
   - Swinject registration → `IOSCompositionRoot`, `UserScope`, `CoreGraph`, typed UIKit factory, or target-local root;
   - old extension handler → current AppIntents or target-local composition path.
4. Keep the obsolete file deleted.
5. Port only missing behavior to the surviving owner. If the equivalent incoming change already auto-merged into `Features/**`, do not duplicate it.
6. Preserve target-local lookalikes. A same-named tvOS file is not evidence that the deleted iOS file should return; distinguish PBX file/build IDs and parent groups.

Typical mappings:

- A changed Swinject initializer registration maps to the manual root that now constructs that type. If the manual constructor is already richer than `main`'s registration, no source change is needed.
- A changed transient UIKit registration maps to the typed factory that creates the view model. Constructor changes must be reflected at that factory call site.
- A deleted legacy Preferences/Auth view maps to its `Features/**` replacement plus focused tests.

After porting, search the live source for every initializer call. A deleted registration can hide a constructor change until a surviving typed factory fails to compile. Adapt incoming tests to the post-Swinject constructor rather than weakening production injection to match `main`'s older initializer.

Audit clean auto-merges for newly referenced dependencies as well as changed initializer signatures. A main-side `UserSessionRepository` change can use `preferences` even though Neo moved session/auth persistence into `SessionKeychainStore` and removed that property. Preserve the new user-status initialization through explicit `Preferences` injection in the repository, shared `UserScope`, and repository test fixture; do not remove the behavior or revert the session-store ownership.

Run an all-target conformer sweep for every incoming protocol expansion. `main` may update its production adapter and mocks while missing Neo-only preview/inert defaults that do not exist on `main`; those stale conformers are a common integration-only compile failure.

## Integrating another line into neo-5.0 (historical: `neo-4.0`)

Preserve the branch boundary in both conflicted and cleanly merged files: a release line's prototype removal does not authorize deleting neo-5.0 Home, recents, rich connection streams, or their adapters/tests. Audit the full HEAD-to-index diff, not only unmerged paths; clean merges can silently remove `VPNConnecting.connectionStatus`, `ProtocolManaging.currentProtocolUpdates`, entire capability files, and mock requirements. Preserve neo-5.0's retired UIKit Main/router deletions instead of importing the release branch's older architecture. Compare the incoming branch's known pre-integration checkpoint to its integration head to distinguish genuinely new behavior from already-squashed composition changes. Keep independent incoming popup width fixes and native layout tests even when unrelated branch-cut changes are rejected. Sweep Neo-only constructor callers such as connection-recents tests when the incoming orchestrator adds dependencies.

## Preserve rich connection behavior while adding typed failures

When the incoming line adds `VPNConfigurationErrors.classified`, keep the Neo orchestrator's status subject, sticky terminal error handling, external commands, recents, and traffic-session boundaries. Map classified upgrade/authentication/offline dispositions into the existing sticky status; keep retryable dispositions eligible for protocol failover and invalid-session handling owned by the injected session manager. Use the incoming shared `ConnectionFailureReason` declaration rather than retaining a duplicate Neo enum.

Retain richer test publisher/cancellation hooks and failover callbacks when adding incoming mock handlers; invoke a connection handler before returning an injected publisher. Reconcile every tuple-based protocol-request emission, including Neo-only traffic tests, with the new request type. Preserve all Neo characterization cases and their buffered error-observation helper; incoming callers of a now-throwing helper need `try` and `async throws`. Add same-protocol forced-reconnect coverage that also verifies traffic continuity.

For the segmented logger, carry the incoming implementation and test suite exactly rather than retaining obsolete single-file compaction tests (see `filelogger-segmented-storage.md`).

## Resolve `project.pbxproj` semantically

Never choose the whole `ours` or `theirs` PBX file. Resolve each object graph independently:

- `PBXBuildFile`;
- `PBXFileReference`;
- parent `PBXGroup` child;
- target `PBXSourcesBuildPhase` member;
- package reference;
- package product dependency;
- framework build-phase member.

For deleted legacy source, remove all four source-membership layers. Preserve unrelated same-name files by their exact IDs.

For useful incoming tests, keep all required layers: build-file object, file reference, test group child, and test Sources entry.

For package replacement mixed with dependency retirement, compute the semantic union. Example pattern:

- Neo removed Swinject but retained old package product A.
- Main retained Swinject but replaced A with package product B.
- Correct result: no Swinject, no old A, and complete B linkage (project package reference, target product dependency, framework build file, framework phase entry, and resolved pin).

Do not keep both old and new products merely because each parent contains one.

An empty PBX group inherited unchanged from the target branch is not a reason to restore its deleted files. Leave it untouched for a minimal merge unless cleanup of that group is explicitly in scope.

## Static validation

Before Xcode builds:

```bash
git ls-files -u
git diff --check
```

Also prove mechanically:

- no conflict markers;
- no retired package/import/resolver/scope references;
- deleted legacy path names and PBX IDs are absent;
- intentional same-name target-local IDs remain;
- each incoming test has exactly one file reference, one build file, one group membership, and one test Sources membership;
- replacement package IDs are complete and old product IDs are absent;
- every changed initializer has all live call sites updated.

Locally, resolve packages, build `Windscribe-Debug` and `WindscribeTV-Debug`, run `fastlane test` (or focused suites), then confirm the exact-head MR gates (`LintCheck`, `UnitTest`, `Build-iOS`, `Build-tvOS`). Package changes affecting a tunnel also require the appropriate physical-device protocol smoke test.

## Pitfalls

- Restoring an entire legacy file to save a one-line behavior fix.
- Recreating Swinject registrations after manual composition already owns the dependency.
- Porting an incoming change twice when it already auto-merged into `Features/**`.
- Deleting a tvOS file because it shares a basename with retired iOS UI.
- Keeping both old and replacement Swift package products.
- Adding a changed constructor parameter to the deleted registration but missing the surviving typed factory.
- Reporting only the intake conflict state after another process resolved the shared worktree.