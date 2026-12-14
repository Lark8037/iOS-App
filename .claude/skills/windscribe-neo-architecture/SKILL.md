---
name: windscribe-neo-architecture
description: Architecture and review rules for Windscribe iOS/tvOS (Project Neo) code. Load before designing or writing any feature, view model, service or extension in the Windscribe iOS repo, and run its self-review checklist before every push or MR. Covers where logic belongs (SOLID, modules for white labels), parity with iOS and main, extensions placement, and comment style.
---

# Windscribe Neo architecture rules

Team direction: the app is moving to a module-oriented, SOLID codebase so white-label apps are easy
to build. Every change should put logic where it belongs, reuse what exists, and keep tvOS and iOS
behaving the same unless a design or the feature owner says otherwise. Work independently: research
first, decide, then explain the choice in the MR; don't leave these issues for reviewers to find.

## 1. Research before designing (every time)

Before writing a view model, service or policy, find how it is already done, in this order:

1. **neo-5.0 iOS** (`Windscribe/Features/**`, `Windscribe/Services/Protocols/**`,
   `Windscribe/Managers/**`): the target architecture. tvOS reuses it (ND-008).
2. **`main`** (legacy, `git show origin/main:<path>`): current product behaviour, especially tvOS.
3. **The plan and DECISIONS** (`docs/neo/`). Plans can be stale; source wins, and say so.

If iOS already handles something, tvOS does the same thing the same way. Never give tvOS a different
behaviour silently. If a difference seems needed, ask or flag it in the MR.

## 1b. Workflow per issue

1. Research (section 1), then agree the approach with the requester when it isn't already settled.
2. Test plan, devices, test accounts and accessibility identifiers: follow `AGENTS.md` › Agent workflow
   rules and `docs/testing/README.md`. Plan on the issue before code, simulator first, and ask the
   device's owner before using a physical device.
3. Code, self-review (section 6), build, run the affected suites.
4. Run the test plan and post results and evidence on the MR.

## 2. Where logic belongs

- **View models are presentation only.** They expose state for the view and forward intents (select,
  connect, disconnect) to a service, then react to what the service reports (status streams, events).
  No session, account, access, network or "busy" policy in a view model.
- **Policy lives in the service layer that owns it.** Connection rules: `ConnectionOrchestrator`,
  `VPNManager`, `ConfigurationsManager.validateAccessToLocation`. Results reach the UI through
  `ConnectionOrchestrator.connectionEvents` (`ConnectionUIEvent`) and presentation handlers.
  Session/account: `SessionManager`, `UserSessionRepository`, session presentation handlers.
- **Missing policy goes into the owning service, with tests there** (e.g. the same-node no-op went into
  `ConnectionOrchestrator.enableConnection()`, not the Home view model).
- **Capabilities go on the protocol that owns the concept**, implemented by the adapter delegating to the
  existing legacy rule (e.g. `SessionProviding.hasAccess(to:)` → `UserSessionRepository.canAccesstoProLocation`).
  Never re-implement a rule that already exists; delegate to it.
- **Don't observe what you don't render.** If state is only needed at the moment of an action or a
  computation, read the provider directly (`sessionProviding.session`) instead of mirroring it with an
  observer.
- **No new outcome/result enums in view models to encode policy.** If you feel you need one, the policy
  is in the wrong layer.
- Presentation: `docs/PROJECT_NEO.md` › Domain services do not present UI (on `neo-5.0`; ND-014). tvOS presents
  through `TVPresentationOwner`.

## 3. SOLID and modules (white-label readiness)

- Single responsibility per type; one primary type per file, file named after it.
- Depend on protocols (capability seams), inject through init or `@Environment(@Entry)`; composition roots
  wire concrete types. Domain types never import UIKit/SwiftUI or reach for windows/navigation.
- Keep feature code inside its feature folder; shared code in `Shared/` with target membership, not copies.
- Prefer extending a protocol's contract (requirement + adapter) over adding helpers to models.
- Think "could another brand reuse this module with different UI?" If the answer needs a rewrite, the
  logic is in the wrong place.

## 4. Extensions

- **Do not add an extension of a type in another type's file.** Keep things compartmentalized.
- Extensions are fine only when they are **exclusive to one project/target** (e.g. a widget- or
  tvOS-only presentation helper living in that target).
- Otherwise add the functionality to the type or protocol that owns it, in its own file.
- Watch target membership: a file compiled into the tunnel extensions can't reference app-only types.

## 5. Style

- `///` doc comments only for API (types, public/internal members others call). Private stored
  properties and private helpers get a plain `//` comment, or none.
- No stray blank lines; match the surrounding file's spacing and MARK structure.
- Named constants and asset enums: `AGENTS.md` › Code style. Copy goes in `TextsAsset`.
- Generated edits (scripts) must be re-read: check the result for broken comments or blank lines.
- **Comments don't restate code.** Reviewers reject comments that repeat what a well-named symbol or an
  obvious mapping already says. Rationale (the defect, the risk, the invariant kept) goes in the commit
  message and MR, not the source. Keep in-tree comments for what a reader can't infer: deprecated-API
  workarounds, ordering requirements, deliberate fail-closed behaviour. Combine enum cases that behave
  the same into one `case` instead of duplicating and explaining.
- **Failure branches must be obvious.** When a result gates a later write or lifecycle step, name the
  condition and return early: `if requiresCompaction && !compactLogFile(...) { return }`. No dense
  nested `guard` that relies on fall-through being impossible.
- **Short, observable boolean names**: `shouldShowEmailPromo`, not `isEligibleForEmailDataIncentive`.
- **No `Legacy` prefix on new code** just because it calls old managers; reserve it for real
  compatibility adapters. Name a type for what it does now (`CustomConfigRemover`).
- **Shared UI primitives are screen-neutral** (`AppGlassButtonStyle`, not `HomeGlassButtonStyle`).
- **New files** use the standard Xcode header with `Created by Claude Agent on <date>.` Don't rewrite
  headers of existing files.

## 5b. Source ordering and components

Apply to every new or materially edited Swift file in the MR, not only the lines under review:

- Properties before every initializer. Exception: in a SwiftUI `View`, the initializer stays before
  `var body`.
- Group by access and kind: public/internal `let`, private `let`, public/internal `var`, computed
  (lazy separate from non-lazy), then private `var`/computed. Public/internal functions together, private
  functions together; never interleave access groups.
- Files of 50+ lines get `// MARK: - ` sections for properties, initializers, public/internal methods
  and private methods.
- **Component pattern:** one environment-reading `*Component` builds the view model and passes it to a
  `*ContentView`. Single-use subviews are private nested types in that file; extract only on real reuse.
  One view model per cohesive component, passed down; views render outputs and call its event methods.
  No callback chains through the view tree, no duplicate state holders, no no-op callbacks for
  destinations that don't exist yet (defer the control instead).

## 5c. Keep it minimal

- **Smallest change that proves the behaviour**, especially in the connection path. No actors,
  continuations, single-flight coordinators or queues because an async call *could* overlap: trace the
  call sites, prove two executions really overlap, otherwise implement the invariant directly. Add
  coordination only with runtime evidence or an explicit requirement.
- When review questions an abstraction, remove it (and its mocks/tests) instead of defending it as
  future-proofing.
- Test-only conveniences stay in the test target (private test extensions), not as production
  initializers.
- **Argue new Neo code in Neo terms.** Legacy UIKit is evidence for behaviour parity, not the reason for
  a SwiftUI design. When a reviewer names a construct ("I meant `ForEach`"), that construct is the subject;
  the rejected alternative gets one line.

## 5d. Commands, presentation and copy

- **No NotificationCenter as an in-app command bus**: `docs/PROJECT_NEO.md` › In-app commands use
  explicit dependencies (on `neo-5.0`).
- Home modal destinations: one optional identifiable presented-screen enum with item-driven
  presentation, not a Boolean per screen. One `ApplicationViewPresenter` on `IOSCompositionRoot`,
  injected, never constructed per consumer.
- **Copy lives in `TextsAsset`.** During Neo UI slices, don't add English-only `.strings` entries;
  translations come in a separate final localization MR, only when requested.

## 5e. Branches and MR etiquette

- **Ordinary production defects target `main`**, even when the issue mentions Neo parity (ND-001;
  `docs/PROJECT_NEO.md` › How Project Neo lands).
- Read review comments from `merge_requests/<iid>/discussions?per_page=100` (the default page can hide
  new threads). Re-read just before committing and again after CI.
- Reply to each addressed thread with the commit, and **leave threads open for the reviewer to resolve**.
- **Never approve or merge.** A push cancels an armed auto-merge; say so, since the reviewer must
  re-enable it.
- A follow-up push invalidates earlier CI evidence: re-verify at the new head (LintCheck, UnitTest,
  Build-iOS, Build-tvOS) before saying it's green.
- "Cancel"/"stop" means stop the running action only (builds, polling, watchers). Don't close MRs,
  delete branches or change GitLab items unless the requester names that action.
- Don't push, open MRs, edit issue metadata or force-push unless the requester asked for that step.

## 6. Self-review checklist (run on the diff before every push)

Run `git diff origin/<base>...HEAD` and check each item:

- [ ] Did I look at how neo-5.0 iOS and `main` do this? Does tvOS behave like iOS?
- [ ] Any session/account/access/network/busy checks in a view model? Move them or delete them.
- [ ] Any new enum/outcome/flag in a view model that encodes policy? Remove it.
- [ ] Any rule duplicated instead of delegated to its owner? Delegate.
- [ ] Any observer for state that isn't rendered? Read the provider directly.
- [ ] Any extension of a type outside its own file (and not target-exclusive)? Move it to the owner.
- [ ] New service behaviour has tests in the service's suite; view-model tests only test presentation.
- [ ] Comments: `///` only for API, `//` for private notes; no comment restating the code; no stray
      blank lines.
- [ ] Source ordering pass (5b) on every new or materially edited Swift file; MARKs at 50+ lines.
- [ ] Gating results use an explicit early return; boolean names are short and observable.
- [ ] No speculative concurrency or abstraction; test conveniences live in the test target.
- [ ] No NotificationCenter command; copy in `TextsAsset`, no `.strings` edits in UI slices.
- [ ] Branch target right (`main` for ordinary defects)?
- [ ] Docs: plan + `docs/neo/STATE.md` updated; decisions in `DECISIONS.md` when settled.
- [ ] Observation `.task` not attached to conditional (possibly empty) content.
- [ ] Build the affected schemes; run the affected suites; push once per stacked branch (staggered).

## 7. Lessons from review (keep appending)

- 2026-10-22 (!1666): added access/account/busy checks and an outcome enum to `NodesBrowserViewModel`;
  all of it already existed in the connection layer. A card press is just select + connect.
- 2026-10-22 (!1666): added a connection-failure message/mapping iOS doesn't have — tvOS must not get
  different behaviour; use the connection events instead.
- 2026-10-22 (!1666): `observeSession` mirrored state that was only read; read the provider directly.
- 2026-10-22 (!1666): put a `SessionModel` extension in `LocationModel.swift`; the capability belongs
  on `SessionProviding`, delegating to `UserSessionRepository`.
- 2026-10-22 (!1666): `///` on a private property and blank lines left by a scripted edit.
- 2026-10-22 (!1666): after reworking code in review, grep the plan and STATE entries for the old names;
  they still described the removed `SessionModel` extension.
- 2026-10-22 (zone 1): `.task { observe() }` on content behind `if viewModel.isVisible` never runs while
  hidden, so the view can never become visible. Attach observation to a container that is always there.
- 2026-10-22: verify on the simulator the requester is actually using (`xcrun simctl list devices
  booted`); install the new build there before saying "it shows Home".

## Future lint rules (ideas to propose)

- Forbid `import SwiftUI`/`UIKit` and `SessionModel` status checks in `*ViewModel.swift` under Neo paths.
- Forbid `extension <Type>` in a file not named after `<Type>` outside target-exclusive folders.
- Forbid `///` on `private` declarations.
