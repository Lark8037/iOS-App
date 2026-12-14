# Neo forward-merge build repair

Use this when repairing compile or lifecycle failures after a `main → neo-5.0` forward merge. There is one Neo branch (ND-019); `neo-4.0` was deleted and its last commit is tagged `archive/neo-4.0`.

This is an integration-repair runbook. It is not permission to revive retired legacy UI or Swinject.

## Route the fix

- If `main` has the same invalid lifecycle, branch from `main`; the normal forward merge carries the fix onward.
- If `main` is valid and the defect exists only in async/forward-migrated Neo code, branch from `origin/neo-5.0`.
- Never patch both targets mechanically: callback-based and async NetworkExtension lifecycles can require opposite edits.

## Reconstruct the merge, not just the blamed line

Use all three merge views:

```bash
git blame <neo-ref> -L <start>,<end> -- path/to/file.swift
git log --all -S 'distinctive source text' -- path/to/file.swift
git show <merge>^1:path/to/file.swift   # Neo-side parent
git show <merge>^2:path/to/file.swift   # main-side parent
git show <merge>:path/to/file.swift     # merge result
```

A squashed forward merge has one parent: use the `main` commit named in its title (ND-019) in place of `^2`.

Blame can preserve the original author on a line reintroduced by conflict resolution, and ordinary `-S` history may not make the bad merge resolution obvious.

For lifecycle state, trace:

- declaration;
- assignment;
- read/guard;
- invocation;
- cleanup/reset;
- framework override signature that owns completion.

Do not “fix” a missing variable by recreating it. If an async API intentionally removed callback storage, an optional compatibility property may compile while making a guard always return and silently skip cleanup.

## Mixed callback/async tunnel regression

A concrete failure mode occurred when the async tunnel-lifecycle migration met later proxy-cleanup work:

- Neo uses `stopTunnel(with:) async` and intentionally removed stored `stopHandler` state.
- `main` still uses the callback override and legitimately declares, assigns, invokes, and clears `stopHandler`.
- A forward merge kept Neo's async declaration side while reintroducing the callback-era delegate guard.

Correct Neo repair: remove only the stale guard and preserve real cleanup:

```swift
case .disconnected:
    stopProxyIfNeeded()
    if vpnReachability.isTracking {
        vpnReachability.stopTracking()
    }
```

Do not add `stopHandler` back to Neo.

When a later `main` commit hardens callback-based startup with a lock-protected exactly-once completion, preserve that behavior without reverting Neo's async override:

- keep `startTunnel(options:) async throws`;
- bridge one private callback-style starter through a checked throwing continuation;
- install the callback once before any fallible startup work;
- route every invalid-config, missing-data, adapter, credential, cancellation, connected, and fatal-error terminal path through one lock-protected completion function that clears before invoking;
- keep the delayed proxy-connect guard tied to whether startup is still pending;
- in async `stopTunnel`, fail any pending start as cancelled, then perform cleanup without adding a stop callback;
- adopt any upgraded adapter method/delegate signatures independently of the lifecycle API.

This is a semantic merge, not an `ours`/`theirs` choice: Neo owns the framework override shape while `main`'s exactly-once invariant owns startup completion.

## Invalid source-character blocker

Compiler failures can cascade after the first error is fixed. Unicode line separators such as U+2028 can render like ordinary whitespace while Swift reports `invalid character in source file`.

- Inspect bytes or code points around the reported line.
- Normalize to repository indentation/newlines.
- Scan Swift sources for U+2028/U+2029.
- Run `git diff --check`.

A tiny deterministic artifact from the same merge may be added to the stabilization MR when it is required by the approved “make the branch build” goal, but disclose the scope expansion.

## Forward merges from `main` (Swinject) into Neo (Swinject retired)

`main` still has `Dependencies/AppModules/**` and Swinject; `neo-5.0` does not.

Modify/delete conflicts in `Dependencies/AppModules/**` and superseded `Modules/**` UI normally remain **deleted**. Do not resurrect an assembly or legacy screen merely because `main` changed it. For every deleted incoming file:

1. Read the `main` delta for the deleted file.
2. Identify the surviving owner on the target branch (`Features/**`, `App/Composition/UserScope.swift`, a typed factory, or another process composition root).
3. Port only behavior that is not already present.
4. Keep the deleted file and all of its PBX file/build IDs absent.

Common mappings:

- a `main` AppModules constructor change → the equivalent `UserScope`, process root, or typed factory construction;
- a legacy UIKit view/view-model change → the surviving `Features/**` screen/view model;
- a view-model initializer expansion → every direct construction site, including typed factories and tests;
- an expanded protocol → production adapters, previews, mocks, stubs, and newly imported test doubles.

Run a **conformance and constructor sweep before the first CI push**. Incoming tests can compile on `main` yet fail on Neo because Neo's protocol has extra requirements. Search all conformers and initializer call sites, not only production code. Preview implementations and private test doubles are easy to miss. A green app build does not prove the unit-test target compiles.

For `project.pbxproj` conflicts, preserve the target branch's removals while selectively taking incoming artifacts that still exist:

- add new test file references, groups, build files, and test-target source membership;
- adopt an incoming package replacement as a complete set: package reference, product dependency, framework build file, target dependency, and `Package.resolved` pin;
- remove superseded package IDs and do not re-add Swinject, deleted AppModules, or deleted legacy handlers;
- parse the final PBX project and verify target membership explicitly rather than trusting the aggregate merge stat.

Forward-merge MRs are squashed; follow ND-019 for the title and merge-base lookup (`neo-post-swinject-forward-merge-conflicts.md`).

## Interpret CI correctly

The current iOS gates are MR-only unless live CI changes:

- `LintCheck`;
- `UnitTest`;
- `Build-iOS`;
- `Build-tvOS`.

A direct branch push with only optional manual deploy/Strix jobs appears `skipped`; that is not a runner failure and is not build proof. A branch can therefore inherit a broken merge even if both parent MRs were green.

For Fastlane/xcbeautify traces:

1. Fetch the failed job trace (`glab api projects/:id/jobs/<job_id>/trace`).
2. Search for actual `❌`, `error:`, `Testing failed:`, and the first concrete compiler diagnostics.
3. Treat `⚠️` actor-isolation/deprecation lines as warnings unless the failed command marks them as errors.
4. Do not diagnose from the final `Exit status: 65` block alone; it often identifies only the compilation batch.
5. When a new head advances past changed files and fails elsewhere, compare failing paths with `git diff origin/<target>...HEAD` to separate the repair from the next pre-existing blocker.

Do not edit `.gitlab-ci.yml` merely to hide a source failure. Before pushing, build the affected schemes locally (`xcodebuild` / `fastlane test`) so the first CI run isn't the first compile.

## Scope expansion and MR hygiene

- Keep the initial repair literal and small.
- A broad DI/target-membership/architecture repair requires tracing first and explicit approval before adding it to the MR.
- Update title and description whenever pipeline evidence changes the real scope.
- Correct an inaccurate diagnosis visibly (when the requester asks you to post): a correction note rather than leaving a false project-history or target-membership claim in review context.
- Explain why `main` does or does not need the same edit.
- Assign/review according to live project convention.
- Do not invent issue linkage, labels, or workflow state for a direct stabilization request.
- Keep auto-merge disabled unless the human explicitly arms it.
- Record meaningful Neo integration repairs in `docs/neo/STATE.md`. Restoring pre-merge Neo intent normally does not require a new `DECISIONS.md` entry.

## Final verification

Before handoff:

1. `git diff --check` passes.
2. Source branch starts at the current intended target head.
3. Cumulative MR diff contains only approved repair files and documentation.
4. Static lifecycle invariants pass; no orphan declarations/reads remain and required cleanup survives.
5. Restored integration files match the proven Neo-side parent when that is the repair strategy.
6. `project.pbxproj` is untouched or has a separately justified minimal membership diff.
7. Exact-head MR pipeline reports all four required jobs successful.
8. MR title, description, target, assignee/reviewer, SHA, and pipeline URLs are read back from GitLab.
9. Never approve, merge, resolve reviewer discussions, or arm auto-merge.

## Pitfalls

- **Adding back removed callback state:** compiles but violates async ownership.
- **Trusting blame across a merge:** can hide the conflict-resolution commit.
- **Calling a skipped push pipeline a failed build:** no automatic build job ran.
- **Chasing warning noise:** find the first concrete `❌` diagnostic.
- **Attributing aggregate merge stats to one subsystem:** inspect exact `project.pbxproj` hunks before claiming membership changes.
- **Restoring the wrong parent:** Neo integration repair normally preserves the Neo-side (`^1`) intent, not `main`'s (`^2`) deleted UI/registrations.
- **Stopping after the first compiler error:** rerun exact-head CI because merge damage often appears as a sequence of blockers.
