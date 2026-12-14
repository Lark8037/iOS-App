# Authoring a Project Neo plan document (`docs/neo/plans/M<N>-*.md`)

Applies when a human hands over a design frame/wireframe and asks for "a document like
`M8-main-screen.md`" for a new milestone or sub-milestone. The deliverable is a plan file
committed in tree — Neo decisions and plans live in the repo, never in agent memory
(`AGENTS.md`, "Decisions and per-issue plans belong in tree").

## Grounding sequence before writing a line

Plans that are written off the design image alone read plausible and are wrong. Run this first:

1. `git fetch` and work against **`origin/neo-5.0`**, not `main`. M8/M9 land on `neo-5.0` only,
   and the iOS/tvOS floor differs between branches — a survey run on `main` will mis-state what
   exists (this exact mistake is logged in `docs/neo/STATE.md` under M6 T6.3).
2. Read `docs/neo/plans/00-roadmap.md` **on `neo-5.0`** — the roadmap's "Sub-issue plans" list
   and the `neo-5.0` copy of `STATE.md` (bottom-up) diverge from `main`'s copies.
3. Read the sibling plan you're being asked to imitate end-to-end and reuse its section order.
   Sibling plans cross-reference each other; check whether one already carved your scope out
   ("Server-list (M8.1) … are separate M8 sub-issues with their own plans") and quote that.
4. Resolve the GitLab issue. Search the project's issues for the topic **before** assuming one
   exists — several M8.x sub-issues exist, but not all. If none exists, say so explicitly in the
   plan header rather than inventing an issue number.
5. Inventory the **legacy surface being replaced** with real line counts
   (`find … -print0 | xargs -0 wc -l`; plain `xargs` breaks on this repo's directory names, which
   contain spaces — `Server List Cells/`, `Static IP List/`, `Custom Config Picker/`).
6. Read the actual protocol files in `Windscribe/Services/Protocols/` before claiming a
   capability is missing or present. Several protocols carry an explicit "**Scope note:**"
   paragraph saying which legacy methods were deliberately deferred — quoting that note is the
   correct justification for extending the protocol now.

## Committing a plan directly to a moving target branch

When the human explicitly asks to commit a plan directly to `neo-5.0` rather than a docs branch, refresh and reconcile immediately before committing. A plan can become stale while it is being discussed even if its own filename does not yet exist upstream.

1. `git fetch origin neo-5.0` immediately before transfer. Record the remote head and inspect changed guidance plus every sibling plan the draft references.
2. Reconcile mutable sibling status before copying. For example, if a referenced M8.1 plan landed while the draft still says “unmerged,” update every active occurrence to “plan landed; implementation pending.” Historical append-only log entries remain unchanged; append a source-refresh entry instead.
3. Use a clean target worktree at the fetched head. If no local `neo-5.0` branch exists, create a dedicated worktree/branch tracking `origin/neo-5.0`; do not switch a dirty feature worktree or commit from a branch that is behind the target.
4. Transfer only the validated artifact, then byte/hash-compare source and target copies. Re-run relative-link and stale-term validation against the **target worktree**, where newly landed siblings actually exist.
5. `git diff --check` does not inspect an untracked file. Before staging, run `git diff --no-index --check /dev/null <plan>` or an equivalent explicit whitespace/content validator. After `git add -- <plan>`, run `git diff --cached --check`, inspect `--name-status`/`--stat`, and confirm only the requested file is staged.
6. Commit with the repository's configured author, then verify: commit parent equals the fetched target head, commit content names only the requested file, the worktree is clean, and `neo-5.0` is ahead by exactly one commit.
7. **Commit is not push.** Push the target branch only when the requester asks.

## Share the plan before an MR exists

When the human asks for a direct link to an uncommitted plan, a local path is not a deliverable. Create a docs branch from the verified live target, stage only the plan, run cached diff checks and commit; push only when the requester asks for the link to be published. Return an **immutable commit-blob URL** rather than a branch URL, then read the remote file with `glab api projects/:id/repository/files/<path>/raw?ref=<sha>` and byte-compare it with the local file before claiming the link is current. Do not create an MR unless asked.

Treat a plan branch as shared: another agent may push while Design answers arrive. On non-fast-forward, never force-push. Fetch, inspect the remote-only commit and changed paths, rebase onto the remote branch, and resolve the document semantically so both sets of decisions survive. Re-run stale-term searches and remote readback after the rebase; overlapping prose can auto-merge into a contradictory plan even when Git reports no conflict.

## Section order (mirror the sibling plan)

Status → Lands on → Goal → Architectural rules → Region map → Component tree →
Capability protocol mapping → Platform reuse (tvOS/M9) → Navigation → Open questions →
PR breakdown → Verification → Execution log.

Notes on the sections that carry the most weight:

- **Status** — state bluntly what exists: design received / prototype in tree / nothing built,
  and whether the issue is filed. Pin the design frame id if you have one; if you only have a
  Slack PNG, say the Figma frame id is TBD rather than fabricating one.
- **Region map** — an ASCII sketch plus a bulleted "read off the frame, explicitly" list.
  Call out what the frame does **not** show (states, badges, empty states) — those omissions are
  the open questions.
- **Architectural rules** — reference the sibling plan's rules by link instead of restating them;
  add only rules genuinely new to this surface, numbered continuing from the sibling's set.
- **Capability protocol mapping** — one green table (already in tree, consumable as-is) and one
  new-protocol table with columns: New protocol | Wraps (legacy, confirmed) | Observation surface |
  Neo surface. Add an "Already covered — do not rebuild" list; it prevents the next contributor
  reinventing a wrapped preference.
- **Verification** — turn the area's shipped bug history into named regression gates. Search
  closed issues for the surface and cite the iids inline. This is what makes the section
  reviewable instead of generic.
- **Open questions** — number them, tag each `(Design)` or `(engineering)`, and give every
  engineering one a stated default assumption so an unanswered question never blocks PR 1.
- **Execution log** — append-only, `YYYY-MM-DD — branch — sha7 — summary; next: <what>`. A
  docs-only first entry uses `(design)` in the sha slot.

## Reconciling the plan when an open question is answered

Answers usually arrive mid-thread, one at a time. Applying one is not a one-line edit:

1. Mark the question `✅ **Resolved** (who, date)` **in place** — never delete it; the sibling
   plan keeps resolved questions visible with their resolution.
2. Propagate the consequence through *every* affected section. A `+`-means-expand answer moved
   through: region map (gained the expanded child level), component tree (renamed components,
   introduced a shared disclosure primitive), architectural rules (sharpened), Goal (a second
   structural win), PR breakdown (which PR owns the model, which questions still block Views),
   and Verification (new greps/checks). An answer that only edits the open-questions list has
   not been applied.
3. Expect resolution to **spawn** follow-ups — list them under the resolved item rather than
   opening new top-level numbers.
4. Add a new execution-log line describing what the answer changed, not merely that it arrived.

## When answers define an MVP

A batch of answers can turn "Open questions" into implementation decisions. Do not leave the plan in an interrogative state after the human has scoped it.

1. Rename/rewrite the section as **MVP decisions and deferred design**. Mark resolved, provisional, and explicitly deferred items separately.
2. Propagate **scope reduction**, not only positive behavior. If search/sort controls are declared visual no-ops, remove their VMs, capability dependencies, routes, preference writes, PR tasks, and tests. Add one assertion that they do not mutate state instead.
3. Treat deferred chrome separately from required behavior. Pro/maintenance badges can be deferred while access/maintenance selection policy remains a regression gate.
4. Turn uncertain indicator styling into a semantic seam only: VM enum → View colour, with `.unknown`/hidden until mapping and thresholds exist. Do not invent thresholds in a plan.
5. For empty states, specify the reusable shape (copy + optional CTA intent) without fabricating final copy or destinations.
6. Verify one backing store can be partitioned correctly before proposing new repositories. Write an exhaustive, mutually-exclusive predicate and test partial legacy records.
7. Reconcile Component tree, capability map, shared-platform boundary, PR breakdown and Verification. Search the live plan for stale `Open Q`, old component names, and tests for features just deferred.
8. Treat **"ignore this for now"** as literal scope removal. Keep the frame observation marked deferred, but remove the View/component boundary, routes, state, capabilities, tests, PR item, and cutover gate; do not ship inert placeholders.
9. When the owner says **"assume a protocol exists; address its source later,"** define the smallest neutral snapshot/stream the View needs and mark backing source/semantics as a deferred follow-up. Do not force an immediate feasibility spike into the visual-plan scope, but state clearly that no implementation exists and production integration still needs one.
10. Preserve established product semantics when the likely change is copy. A `FASTEST LOCATION` label can rename Best Location without changing its lowest-latency-among-accessible-locations policy.
11. If the owner identifies an affordance as equivalent to the current app, inspect that live source and propagate its complete contract—availability, selected/in-flight state, mutations, persistence, failures, and routes—not just its button labels.
12. If the owner later defines a new label's product meaning, re-sweep source by **domain concept**, not display string. An absent `BUILD A PLAN` string did not mean absent backing data: existing `session.alc` plus `LocationModel.shortName` already represented à-la-carte location entitlements. Separate the derivable read projection (existing capabilities, no new store) from still-missing purchase UI/routes and account-visibility rules.

13. When the owner says frames are a port of another platform's settings and to **keep the current target-platform options**, treat the frames as style/layout only. Replace any per-row frame inventory with a parity table of what the target screen *shows today* (not every method its legacy VM still carries), list unadopted frame rows once, and resolve the related questions in place.
14. Separate **logic** from **UI** in removal scope. "Remove screens and view models, keep the logic" means listing removable files (controllers, cells, xibs, routes, legacy VMs, factory methods) separately from kept repositories/protocols/models/connection branches, and verifying already-saved targets still connect after their list entry disappears.
15. When backing data for a designed control is unconfirmed (e.g. region chips over an API field seen only in a fixture), ship a data-driven reduced version (All/Favorites) and move the rest to a named deferred section with backend → model → shared-layer → View steps, instead of an open question that blocks the first version.

The result should be MVP-implementable: remaining Design input may alter chrome/content without reopening the architecture.

## When a second design frame supersedes the first

Design iterates mid-thread; a follow-up frame often **restructures** rather than refines. Do not
merge the two into a composite that describes a screen nobody designed.

1. Say so explicitly in **Status** and in the region-map heading: "Frame 2 supersedes Frame 1"
   (or list both dates), and note where the frames agree — agreement is the part that is settled.
2. Record the deltas as a **"what changed — read these as corrections, not additions"** list.
   Naming them corrections stops the next reader treating a removed element as still in scope.
3. **Delete the stale ASCII map.** Keeping both region maps is the failure mode: it doubles the
   surface a reviewer must reconcile and leaves dead elements looking live.
4. Re-check capability tables against the new frame — required work can grow **or shrink**. A new heart may promote `FavouritesEditing`; a later frame removing PINNED IP means the partition remains source knowledge but leaves the visible MVP. A removed sliders control must disappear from component tree, dependencies, PR tasks and tests, not survive as an inert remnant.
5. Re-check **identity** consequences. More projections means more places one object renders; see `references/neo-swiftui-list-construction.md`.
6. When Design supplies state variants (PERSONAL / ALL-Pro / ALL-Free), write each canonical state separately and derive one accessory-precedence table. Example: locked Free node = PRO-only; accessible/ALC node = status+heart; Pro account nodes = status+heart.
7. Keep a running **"still not shown"** list (maintenance, exact empty-state copy, status thresholds) so undesigned states remain deferred rather than assumed dropped. Conversely, once a new frame resolves chrome such as PRO badges, remove it from the deferred list and add exact tests.
8. New labels with no source equivalent (e.g. BUILD A PLAN) stay visual placeholders after a source sweep; do not infer they own a removed section's data. Record obvious mockup anomalies (e.g. a duplicated location row) and keep data-driven uniqueness until Design confirms otherwise.

### When full-size target-platform frames replace compact directional frames

A full device frame can settle platform chrome and defaults without replacing every prior state variant.

1. Give the full-size target-platform frame precedence for presentation, safe areas, control containers, spacing, and initial disclosure state. An edge-to-edge device frame with the system status bar and no card boundary is a full-screen presentation, not evidence for retaining an earlier rounded-sheet assumption.
2. Preserve older variants only for dimensions the new frames do not replace. If Mobile supplies PERSONAL and ALL-Free but no new ALL-Pro, use the new Mobile hierarchy/chrome for both accounts while retaining the older Pro access matrix until Design replaces it.
3. Read small visual changes as product state: separate circular header buttons, filled versus outline heart, every section collapsed, `+` collapsed versus `−` expanded, and vertical child guides belong in component contracts and verification—not just the ASCII map.
4. Treat visible names/counts as model examples. Never hard-code `201`, child count `5`, or a screenshot nickname; bind them to `locations.count`, `datacenters.count`, and model copy.
5. Remove superseded anomalies and stale follow-ups. If the newer frame no longer duplicates a location and resolves `+`/`−`, delete the anomaly/open question and replace related tests rather than preserving historical uncertainty in active sections.
6. A control can reappear visually while remaining behaviorally deferred. If the owner already said search/sliders are no-op CTAs, restore their View chrome but do not resurrect search/order VMs, preference writes, routes, or tests.

## When a follow-up frame is a state variant

A connected/loading/error frame can add state-driven content without superseding the base layout. Do not merge the states into one impossible composite or call Frame 2 a replacement when only values/visibility change.

1. Add **canonical state variants** under the current region map (for example Disconnected / Connected) and list the precise delta: action label, fields that appear/disappear, endpoint identity, IP, totals/rates, and state treatment.
2. Treat frame values as examples only. IPs, byte counts, rates, node names, and graph paths are runtime data, never constants.
3. Reconcile every affected section: Goal, region map, "still not shown," component tree, capability map, platform reuse, open questions, PR breakdown, verification, and execution log. Remove stale claims such as “connected state not shown” or “IP is not needed.”
4. Separate telemetry from decoration. A compact labelled sparkline/rate row is data; a large wave/particle field is decorative unless Design explicitly defines data coupling.
5. Preserve prior exclusions in every state. Desktop window chrome or a desktop-only mode menu does not enter iOS scope because it appears in the connected frame.
6. Before calling unlabelled dots/icons unresolved, search the current screen's component source, assets, selectors/actions, and view model. Visual shorthand often preserves an existing CTA without text. If no source equivalent exists, keep it unresolved; if the human identifies it as an existing control, trace and propagate the complete current behavior (availability, expanded/collapsed state, mutations, persistence, in-flight state, failures, routes, and verification). For Main's connected-IP Bridge API CTA, see the current Main plan in `docs/neo/plans/`.

## Runtime-data source audit for design plans

Every new live value needs a proven lifecycle before the plan calls it implementable:

1. Trace the field to an existing capability or verified lower-layer source across **all supported tunnel protocols and processes**.
2. Distinguish a source inside one Network Extension from an app-consumable cross-protocol seam. An unused app-message handler is not yet a product capability.
3. If parity is missing, follow the owner's scope decision:
   - when source feasibility is in scope, add a spike and make real data a cutover gate;
   - when the owner explicitly says to assume a provider and address it later, model the smallest neutral capability as an assumed dependency, record that no implementation exists, and defer backing source/semantics to a follow-up. Do not let the visual plan invent values or grow into an unrequested tunnel-source investigation.
4. Prefer one minimal neutral snapshot + `AsyncStream` for related values (cumulative bytes + current rates). Let the ViewModel retain bounded presentation history for a sparkline; do not invent a graph store.
5. Pin unresolved semantics: reset scope, bytes-vs-bits formatting, sampling interval, history window, counter rollback, foreground/background behavior, and unavailable state.
6. Verify teardown: sampling stops after disconnect/off-screen, and stale connected IP/counters cannot survive into disconnected/error states.

At the 2026-08-03 `neo-5.0` audit for connected Main telemetry, source pointers were:

- `WireGuardTunnel/PacketTunnelProvider.handleAppMessage` could return runtime configuration for message `0`, but no app-side `sendProviderMessage` consumer existed.
- `PacketTunnel/PacketTunnelProvider.handleAppMessage` echoed the request and exposed no OpenVPN counters.
- The system-managed IKEv2 path had no shared traffic-counter source in tree.

Reverify these paths live; they are audit pointers, not permanent impossibility claims.

## Route and cutover feasibility from design frames

A visible chevron is a required intent, not proof that a destination exists.

- Resolve the concrete route owner before writing “bridge to legacy.” If the legacy list is embedded in a monolithic controller with no standalone destination, state that and block cutover on the owning rebuild.
- A provisional route case may express intent, but verification must require a real destination rather than a placeholder.
- Required but unnamed CTA chrome cannot silently disappear by default: Design resolution plus functional implementation is a cutover gate. **Exception:** when the owner explicitly says to ignore/defer the group, keep only a source-frame note and remove every implementation artifact and gate until Design returns.
- A disclosure chevron does not prove which destination it opens. Keep the interaction open unless the requirement or an existing decision names the target.

## When a design from another platform revises the target screen

A desktop or tvOS frame can define shared hierarchy for iOS without becoming an iOS design contract. If the human asks for a separate `*-revised.md` plan rather than an edit to the existing plan:

1. **Preserve the original plan as the implementation and architectural record.** The revised file owns the visual delta, new region map, and follow-on work. Do not silently rewrite history or create a second feature implementation.
2. **State provenance and confidence precisely.** Name the supplied artifact and date, say it is a directional cross-platform reference, and keep the target-platform Figma/frame ID `TBD` when none was supplied. Do not call the direction approved or signed off.
3. Split the frame into three explicit lists:
   - shared/adopted hierarchy;
   - source-platform-only chrome excluded from the target (for example desktop window controls or mode menus the human explicitly ruled out);
   - target-platform states still not shown (connection phases/errors, access states, empty/loading/offline, long text, Dynamic Type, unread state, landscape/iPad, motion semantics).
4. **Write corrections, not a composite.** Removed regions must leave the target composition everywhere: region map, component tree, routes, dependencies, PRs, and verification. If Main loses an inline browser, remove its local expansion state and give the full-list transition a real route.
5. **Separate visible removal from data deletion.** A surface can stop rendering Best/Recent/Favourites while the location-list flow still owns favourites, latency, selection, or recents. Do not delete protocols or persisted stores as collateral cleanup. Verify the current implementation's exact bookkeeping semantics before describing them (for example connect initiation versus confirmed success).
6. **Resolve live capabilities before proposing new ones.** For the revised Main direction, existing examples include `ConnectivityObserving` for live network identity, `ProtocolManaging` for protocol+port, `LocationSelectionProviding` + `ServerProviding` for the selected node, `VPNConnecting` for connect/status, and existing destination Screens for Settings/News Feed. A purely visual animation does not justify a service.
7. **Unknown CTAs remain semantic unknowns.** Do not invent `.action1`/`.action2` routes, capabilities, selected-state rules, or side effects. If Design wants an exploratory prototype, an inert component boundary may be appropriate; if the owner says "ignore this for now," remove the component, routes, state, tests, PR work, and cutover gate entirely while retaining a deferred source-frame note.
8. Keep animation in the View layer unless Design defines phase-specific semantics. Require Reduce Motion behavior, off-screen cancellation, and no layout churn; do not invent phase colours/speeds from a still image.
9. Before handoff, verify each human bullet literally appears in the plan and relative links resolve. Also search for confidence leaks such as `approved` when the Status section says directional/TBD.

## When Design supplies an interactive prototype

An interactive prototype is stronger evidence for transitions and state visibility than still screenshots, but it is not production behavior. Use it to verify what Design actually encoded before expanding the plan.

1. Inspect every reachable state/action systematically: initial/disconnected, connecting, connected, disconnecting, menus, disabled controls, navigation, and any exposed error state. Capture one screenshot/state inventory per transition; do not rely on memory of the animation.
2. Separate **observed prototype behavior** from current-app parity and engineering policy. A button animation can settle chrome; production availability/access gates still come from source unless Design explicitly changes them.
3. If the share URL requires authentication, never request credentials in chat. Prefer the prototype's own **Download/Export** action and ask for the actual `.html` artifact. For Chrome fallback, save **Webpage, Complete** and zip the `.html` plus companion `_files/` directory; a plain Save may capture the surrounding editor/login shell instead of the prototype.
4. If Chrome saved the wrapper, use DevTools Network while authenticated, reload, filter for the named `.html`, open/copy that request URL in the same session, then save the actual artifact. Ask the human to attach the exported HTML/ZIP rather than exporting cookies or tokens.
5. Treat an exported ZIP as executable web content. Inspect its manifest and total expanded size first, reject path traversal before extraction, and unpack only into an isolated temporary directory. Identify the real entry HTML and supporting assets before opening anything.
6. Serve the export over loopback HTTP rather than relying on `file://`; relative modules, fonts, iframes, clipboard APIs, and asset loading often behave differently from a real origin. Keep the server temporary and stop it after evidence collection.
7. Exercise the local prototype with Playwright and capture each state transition separately. Record visible text, DOM insertion/removal, computed animations, disabled state, menu contents, and navigation. A pointer cursor or chevron is not proof of behavior: compare before/after state and inspect whether an actual handler exists.
8. When an embedded WebGL/canvas animation loses its context under headless rendering, first retry Chrome with software WebGL: `--use-angle=swiftshader --enable-unsafe-swiftshader --enable-webgl --ignore-gpu-blocklist`. Verify the frame's `gl.isContextLost() == false`, then capture timestamped frame sequences/contact sheets for each state and compare the pixels with the actual host→iframe `postMessage` settings. If software rendering is unavailable, do not claim visual verification: inspect source, capture runtime messages, and report the rasterization caveat. Source/messages prove constants and transitions, not final pixel fidelity.
9. Separate mock implementation details from product contracts. Auto-connect timers, random traffic values, sample ports/IPs, fixed copy, one-second ticks, graph-window lengths, and immediate disconnect resets are prototype scaffolding unless the owner adopts them. Use them to explain the design reference and add anti-hard-coding checks, not to define business state or telemetry semantics.
10. Reconcile findings through every affected plan section—canonical state variants, component tree, capability map, routes, MVP decisions/deferred design, PR breakdown, verification, and execution log. Remove questions the prototype resolves, but keep source/lifecycle gaps and owner-deferred scope explicit. Where the prototype conflicts with a direct owner decision or current-app contract, record the discrepancy and keep the approved behavior until the owner resolves it.
11. When the owner adopts a prototype menu with mixed actions, trace each row separately. Reuse existing capabilities/preferences/writers, keep platform-local effects such as clipboard feedback in the View, and gate only the rows whose prerequisites apply. Inspect the backing model for coupled state before writing independent toggles—for example, a pin stored as metadata on one favourite row cannot be modelled as a separate boolean without a data decision.
12. If access remains blocked and no export is available, report the narrow blocker and stop. Do not synthesize animation timings or interaction behavior from the screenshots.

## Pitfalls

- **Patching the execution log corrupts it silently.** Entries are single very long lines. A
  find/replace anchored on the *start* of the newest entry splices new text into the middle of
  the old one, producing one corrupted mega-entry that a diff summary won't reveal. Anchor on a
  unique **tail** fragment of the target line, or append by anchoring on the `Append-only …`
  header. To reorder entries, write a tiny script to a temp path and run it — a line swap is not
  expressible as text substitution. Always re-read the last two lines after editing.

  Reliable procedure: append by anchoring on the last entry's trailing `next: …` clause, then
  run `grep -n "^- 20" docs/neo/plans/<file>.md` and confirm count and chronological order.
  Several entries in one sitting: write the whole log block once.

- **Don't invent an issue number.** If the sub-issue box on the parent umbrella is still
  unchecked, write "not filed yet" and name the parent issue the plan should be filed under.
- **Naming follows ND-011.** New Neo code names the connectable object `Node`; `Location` is
  reserved for the legacy/backend grouping concept. User-facing product copy is exempt —
  "Best Location" and a screen titled "Select a Location" both keep their wording. The roadmap
  still says "Server List" while the code says "Nodes"; flag that mismatch rather than silently
  picking one.
- **Check for a coupling to the sibling screen.** M8.2 left "See All" as a component-local
  `isExpanded` toggle with a comment saying promote it to a route only when a separate
  destination exists. A new list-screen plan must own that rewire (emit an intent, delete the
  toggle) — leaving both behaviors live is the failure mode.
- **Legacy repositories are not uniformly observable.** `LocationListRepository` and
  `CustomConfigRepository` expose `CurrentValueSubject`s; `StaticIpRepository` is a plain array
  with an `async throws` refresh and no publisher at all. An `AsyncStream` adapter over the
  latter has nothing to observe — surface that as PR 1's first task, alongside the `Sendable`
  pass that M4/M8.2-PR1 had to run on their own peers.
- **Duplicated legacy gating is a deliverable, not trivia.** Where several legacy view models
  re-derive the same policy (maintenance / Pro-ALC / already-connecting appears in four list
  VMs), state collapsing them into one path as an explicit architectural rule and add a grep to
  Verification proving the gate appears once.
- **Argue the new design in SwiftUI terms; a construct-name correction re-centres the section.**
  Both rules live in the windscribe-neo-architecture skill. For this repo's SwiftUI conventions
  (no `List`, no `DisclosureGroup`/`OutlineGroup` in tree) see
  `references/neo-swiftui-list-construction.md`.
- Keep prose concrete. Reviewers reject explanatory padding; the plan should read as decisions and
  measurements, with rationale in the log entry rather than restated per section.
