# Project Neo cross-branch MR intake

Use when an iOS issue spans legacy behavior plus a Neo-only screen, or depends on work merged to `main` that has not yet reached `neo-5.0`.

## Resolve the target from release ownership, not every mentioned surface

1. Fetch `origin/main` and `origin/neo-5.0` and read ND-001 before creating a branch.
2. Default a normal production defect to `main`, even when its acceptance criteria mention Neo parity, Neo inline feedback, or a future Neo consumer. Ordinary iOS issues are fixed into `main` (ND-001).
3. Put the shared classifier/service/recovery fix and current legacy UI behavior on `main`. Let the normal `main → neo-5.0` forward merge carry the shared code; adapt the Neo-only UI when that merge lands or in an explicitly scoped Neo follow-up.
4. Target `neo-5.0` directly only when the requested change itself is genuinely Neo-only or irreversible-forward: deployment-floor lifts, deletion/replacement of current-release paths, or code that cannot ship from `main`.
5. Verify the actual changed path set on the chosen target. The presence of `ConnectionStatus.error`, `Windscribe/Features/Home`, or the phrase “legacy and Neo” in the issue is not, by itself, a target-branch instruction.
6. Record target divergence with `git rev-list --left-right --count origin/main...origin/neo-5.0` only after branch routing is settled; divergence is an implementation constraint, not a reason to move a normal defect to Neo.

If the issue asks for both current and Neo feedback but Neo files do not exist on `main`, do not import Neo-only files into the normal bug-fix MR. Deliver the shared typed contract and legacy presentation on `main`, state that Neo inherits the contract through the forward merge, and keep any later Neo adaptation bounded to that merge/follow-up.

## Main dependency not yet in Neo

If a required fix is merged to `main` but absent from `neo-5.0`:

- do not reimplement the behavior from memory;
- do not pull all outstanding `main` commits into the feature MR merely to obtain one prerequisite, because that turns the feature diff into an implicit forward merge;
- inspect the exact dependency commit and its tests first;
- a dry-run merge can reveal whether normal reconciliation is narrow; abort it if it introduces broad unrelated files/conflicts;
- when the exact reviewed prerequisite patch applies cleanly to Neo, port that patch as its own commit, preserve its tests, cite the source commit/MR in the commit message and MR description, then implement the new issue on top;
- if the prerequisite cannot be ported safely or requires product decisions, report the concrete blocker immediately and obtain an owner decision rather than silently replacing the implementation with a plan.

This is especially important for connection work: a later classifier/recovery MR must preserve the bounded retry and terminal-error invariants already delivered by its prerequisite rather than recreating an older path from the stale Neo target.

## Concurrent `main → neo-5.0` merge during a port

Immediately before pushing and again before creating the MR, fetch `origin/neo-5.0`. A scheduled or owner-triggered forward merge can land while the port is being prepared.

If the dependency has become an ancestor of the live target:

1. Stop duplicate branch/MR creation; do not manufacture a no-op MR merely to trigger CI.
2. Verify the merge result retained the complete task-specific behavior across the Neo UI/model, preference or service seams, runtime consumer, bundled artifacts, focused tests, and Xcode target membership. Ancestry alone is insufficient because merge conflict resolution can discard a hunk.
3. Compare the live target’s task-specific bytes and invariants directly. A triple-dot diff from the port branch’s stale base misleadingly includes target advancement and is not proof of a remaining feature delta.
4. Report the existing implementation MR and its exact-head pipeline separately from the forward-merge target pipeline; the latter may be skipped under MR-only CI rules.
5. If the forward merge retained everything, leave the local candidate unpushed and return the canonical target commit. If a concrete gap remains, rebuild the MR from the updated target with only that gap.

## “Open an MR to work on this issue”

Treat this as an implementation request by default (the request itself is the requester's go-ahead to push the branch and open the MR). Create the branch, implement the issue, add the focused tests, and open the MR with the real code diff. Adding the requester as reviewer reinforces that they expect reviewable implementation, not a Markdown placeholder.

A plan-only Project Neo MR is appropriate only when the human explicitly asks to review the plan/design/baseline before coding or explicitly asks for an empty collaboration shell. In that exceptional case, state that scope clearly, use `Relates to`, and do not imply implementation exists. Otherwise:

1. Branch from the verified target.
2. Resolve or port required prerequisites transparently and separately.
3. Implement the complete requested behavior and tests.
4. Use only a non-closing `Relates to`/`Refs`/plain-URL issue reference; never add an issue auto-closing directive, even when the MR owns the acceptance scope.
5. Verify the exact requested reviewer, target/source/head, implementation path set, Draft/readiness state, issue relationship, and exact-head MR-event pipeline.

## Repairing a wrong-target MR

Do the repair only when the requester asks. When a normal fix was accidentally based on `neo-5.0`, do not merely retarget that source branch to `main`: GitLab would expose Neo-only ancestry/files as part of the MR, and apparent conflict repair can silently import the wrong architecture.

1. Create a clean worktree/branch from the live `origin/main`.
2. Transplant only the applicable implementation commit(s), using `cherry-pick --no-commit` when useful so modify/delete and rename conflicts can be resolved before a new commit is created.
3. Drop Neo-only paths and adapt the presentation seam to the actual `main` owner (`ConnectionViewModel`/legacy bindings rather than Neo `ConnectionStatus`/`ConnectionOrchestrator`). Preserve shared classifier/recovery/provider code and put focused tests into files already registered with the main test target when practical.
4. Verify the replacement target-relative path set contains no Neo-only files, then create the replacement `main` MR and assign the requested reviewer.
5. Cross-link the replacement in both descriptions/notes. Close the wrong-target MR as superseded only when the requester asks, and keep its branch until the replacement MR and exact-head pipeline are verified.

This correction is a new branch/MR, not a force-push rewrite of the already-reviewed wrong-target artifact.
