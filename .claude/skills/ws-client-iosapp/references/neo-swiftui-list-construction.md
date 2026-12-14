# Neo SwiftUI list construction and screen-rebuild rationale

Applies to Project Neo screen rebuilds in `Windscribe/Features/**` (M8.x and M9), especially any screen rendering a large or nested collection. Verify all in-tree claims live; the sweep below is a dated snapshot of `neo-5.0`.

## Separate cells, shared small components

For the Locations screen, use a simple dedicated View for each actual row type (Location, Node, Favourite, Static IP, Custom Config and other distinct surfaces). The owner's revised direction supersedes the earlier universal typed-row renderer: reducing the number of Views made conditional composition more complicated. Each cell owns its layout and required content. Reuse small components such as the circular flag, PRO badge, favourite heart, disclosure control, latency dot and milliseconds label. Forward a component action to its owning cell/list; heart activation must never select/connect. Do not hide the universal renderer behind one-line per-type wrappers, add a per-row subscription/VM family, copy UIKit inheritance, or introduce a recursive rendering framework. Shared domain identity, selection policy and semantic values can remain shared. Keep the flag/guide column fixed; missing artwork alone does not imply hierarchy.

Keep server load and measured latency independent. Verify current `main` before applying parity: at the audited source, latency levels are <=100 ms strong, <=250 ms medium, then weak; negative measurements are unknown, numeric labels require >0. Server load is green below 60%, yellow below 89%, then red; it is not a substitute for missing latency. The server-load preference must not hide latency. Positive milliseconds labels use the exact same shared colour mapping as latency dots, including threshold boundaries; unknown/zero numeric placeholders remain neutral. Verify both rendered components rather than asserting only their semantic levels. Static IP and Custom Config have no server-load value. Use the latest product contract for heart visibility: Static IP now supports favourites, including its Favourites projection; Custom Config does not. Earlier no-Static-IP-heart passages below are superseded. Preserve current settings/persisted display choices rather than restoring old bars merely to copy legacy presentation.

Verify indicator semantics independently of its name: the supplied Mobile HTML ties its dot to `latencyDisplay` and synthesizes milliseconds from a string hash, while the app separately exposes `netLoad`. Do not conflate these sources or invent a healthy default. Source review is not rendered verification when browser execution is unavailable.

## ALL list: flat visible items and sort parity

For the ALL list, expose one ordered `[NodeListItem]`, not `NodeListSection` objects with child-row arrays. Iterate the sorted location array, append its disclosure item, then check expanded-ID membership and append datacenter items only when expanded. Rebuild on expansion/collapse without expansion animation; do not construct hidden child items. Keep kind, context-scoped ID, disclosure state and action descriptions on the item. This supersedes the older nested-render-tree recommendation below and leaves one plain `ForEach` surface for later Search.

Use a Set only for expanded location IDs, never to derive display order. Preserve provider arrays as the source and restore them when returning to Geography/default. Inspect the live legacy ALL sorter before porting behavior: Geography is a pass-through over the repository's server-sort-order projection; Alphabet compares location names and does not alphabetize child nodes; Latency orders locations by best child ping and expanded children by ping, puts missing/`-1` last and preserves source ties. Read the existing preference and latency snapshots/streams. Ranking a collapsed location in latency mode still requires reading its child ping values, but not constructing or sorting hidden child items. Do not mix favourite-list-specific city/nickname ordering into ALL or conflate latency sorting with the still-deferred indicator styling.

## Framing

Argue SwiftUI designs in SwiftUI terms and lead on the construct the owner names; legacy `UITableView` mechanics are parity/bug-history evidence only. The rule itself lives in the windscribe-neo-architecture skill ("Argue new Neo code in Neo terms").

## In-tree conventions (swept across `Windscribe/Features/**`)

- **`List` appears nowhere.** Every Neo screen — `PreferencesMainScreen`, `AccountScreen`, `RobertScreen`, `ProtocolSwitchScreen`, `HelpMeScreen`, `NodesBrowserView`, `PlanUpgradeScreen` — is `ScrollView` + `VStack` + `ForEach` with explicit `Rectangle()` dividers. Follow it; custom brand chrome would otherwise fight `List`'s default separators/insets/backgrounds/selection.
- **`DisclosureGroup` / `OutlineGroup` appear nowhere.** Expansion is hand-rolled (header + `ForEach` over sub-items + explicit dividers). `Windscribe/Features/Help/Views/HelpExpandableListView.swift` shows the pattern on `main`; it no longer exists on `neo-5.0`.
- **`ScrollViewReader`** is already used by `PrivacyInfoScreen` and `EnterCredentialsScreen` — the known pattern for programmatic scrolling.
- Existing screens wrap a plain `VStack` because they render on the order of a dozen rows. That does **not** generalize: a plain `VStack` inside a `ScrollView` builds every row body eagerly, so a large collection needs `LazyVStack`. Say so explicitly when diverging, since it is a deliberate break from the surrounding pattern.

## Name the domain hierarchy before naming Views

Do not infer domain type from flag art, screenshot copy, or a familiar geography word. Read the live models first.

For the audited node-list hierarchy:

- `LocationModel` is the outer grouping and owns `[DatacenterModel]`.
- One country can have several `LocationModel` entries (for example Canada East/West and multiple US entries), so the outer component is `LocationRowView`, never `CountryRowView`.
- Per ND-011, a connectable `DatacenterModel` is called a **Node** in new Neo code.
- Describe and name the tree `Location -> Node`: `NodeListItemID.location`, `LocationRowView`, `NodeRowView`.
- Keep product copy such as “Select a Location” / “Fastest Location”; product language and code-domain identity are separate concerns.

Before drafting a component tree, answer explicitly: what is the grouping object, what is connectable, can one displayed country contain several group objects, and which terms are product copy rather than code types?

## `ForEach` identity hazards

Stable, unique ids or expansion/insertion animations attach to the wrong rows and row state follows the wrong item across a data refresh. Recurring hazards in this codebase:

- **Cross-level id collision.** Domain ids are frequently plain `Int` and can coincide across levels (`LocationModel.id` vs `DatacenterModel.id`). Never key a nested `ForEach` — or an expansion `Set` — on the raw `Int`. Use a composite `enum …ID: Hashable` with one case per level.
- **`id: \.self` over a mutating row.** Several screens use `ForEach(..., id: \.self)`; that is fine for static string menus and wrong for rows whose content mutates (latency ticks every ping cycle, net load, favourite state). Identity would change with the value and tear the row down mid-animation. Conform rows to `Identifiable` with an id that **excludes** volatile display fields.
- **The same domain object rendered in several projections at once.** This compounds fast as designs add sections. A normal node can render as Recommended + Recents + Build a Plan + Favourites + `ALL → location` — up to five `ForEach` rows for one node. Ids must therefore be scoped by *scope + section*, not just by object, or SwiftUI sees duplicates and row state/animations cross-talk. Especially easy to hit because `FavouriteModel` carries only ids and is joined with `ServerProviding` for display.
- **Scope/tab switches must not reuse ids across scopes.** When a screen splits into segmented scopes (e.g. `PERSONAL` | `ALL`) that render different trees, both may be alive in the hierarchy or animate between each other. Include the scope in the id.
- **Build one row shell, but make trailing presentation contextual and access-aware.** Reuse `NodeRowView` for shared identity fields. Recommended, Recents, Build-a-Plan, Favourites, and accessible ALL nodes render status + heart; an inaccessible premium node renders `PRO` only. Pinned rows (if a later design surfaces them) pass no favourite action; Static IP and Custom Config use separate row types and never render a heart. Do not infer heart visibility from the backing table.

## Bounded sheet-shell slices

- Treat an explicitly authorized container/tab slice independently from the full list plan. For the Locations tabs, put the scope enum/display copy and selected scope in a small `@Observable @MainActor NodeListViewModel`, owned by the View through `@State` for that presentation. Do not keep a second selected-scope property in the View. Reuse one sheet view at the real entry points; do not add inventory VMs, service capabilities, counts, sample nodes or cells ahead of their tasks.
- Confine selector-only animation to the selector's animatable geometry. Use a nil-animation selection transaction and disable animation at the content boundary; a parent `withAnimation` or paging `TabView` can otherwise animate content that must change immediately. Respect Reduce Motion and RTL independently.
- Build and run the native hosting/render/action tests locally with Xcode on a simulator; PBX membership checks and source asset checks do not prove bundle loading, presentation lifecycle or VoiceOver. List the still-unrun sheet-entry/dismiss/reopen smoke gates honestly.

## Row actions and presentation state

- Keep the row's primary select/connect action separate from trailing controls. In heart-enabled contexts the favourite heart is its own `Button`; tapping it must not bubble into connection.
- Model one semantic trailing state in the platform-neutral VM, e.g. `.statusAndFavourite(indicator, isFavourite)`, `.pro`, `.none`; the View maps it to dot/heart/PRO chrome.
- Access classification comes from existing Pro/ALC/session policy, never View logic: Pro account nodes are accessible; Free-user locked premium nodes show `PRO` only; Free/ALC-accessible nodes show status + heart.
- Heart visibility is a product-context rule: Recommended, Recents, Build a Plan, Favourites, and accessible ALL nodes show it; inaccessible PRO rows, Static IP, Custom Config, and pinned rows (if later surfaced) do not.
- Recommended/Fastest is a concrete resolved node when the design renders it like every other node. It follows the same row/heart contract rather than preserving the legacy abstract "Best Location" interaction by accident.
- Keep expansion as presentation-local state, stable across live refreshes/scope switches. The selected tab scope and scope enum belong in the presentation-owned `NodeListViewModel`, not directly in the View; the View owns only that VM's lifetime through `@State`. Add UserDefaults/session persistence only when Product asks.

## Persistent add rows and config removal

For the PERSONAL Static IP and Custom Config sections, keep the add action as a stable last child when expanded, regardless of inventory count; do not make it empty-state-only or count it as a target. Use a distinct context-scoped action-row identity. Static IP reuses the live main purchase URL helper; Custom Config uses the real file-import flow. For removal, inspect main's existing copy, destructive confirmation and protocol-specific repository cleanup before adding UI. A `LazyVStack` does not supply List swipe actions: prefer an explicit accessible trash control when the gesture design is unspecified, forwarding removal to the owner without selecting/connecting. Reuse existing dark-mode delete artwork and separator background, require Cancel/Remove confirmation, and preserve selected-target/disconnect cleanup in the domain adapter rather than deleting only the displayed row.

For every filled-heart tap, including Favourites, ALL, Recommended, Recents, Build-a-Plan and Static IP projections, require the existing main-branch favourites confirmation before removing. Preserve `TextsAsset.Favorites.removeTitle` / `removeMessage` and Cancel/destructive Remove copy. Empty-heart additions stay immediate. Confirm by captured raw ID, not by toggling again; cancellation writes nothing, stale/already-removed/session-cleared confirmations must not re-add data or affect another account.

## Recents ownership

Keep Recents persistence behind the existing `Preferences` owner. Inject `Preferences` into `NeoRecentNodesStore`; put its stored key and read/save/clear operations in `SharedKeys` and `PreferencesImpl`, not direct UserDefaults calls in the capability or composition. Preserve the existing key/format when changing the API to typed IDs. Exercise the actual Preferences implementation with an isolated storage dependency rather than copying its persistence logic into a fake.

Use `ConnectionOrchestrator`'s existing `.validated` event for app-managed Recents recording, not a tap or raw Network Extension `.connected`. Before extending configuration DTOs/builders, check the existing attempted-host preference and server inventory: `getLastNodeIP()` is populated with a hostname by the regular builders, despite its name, and the matched server supplies the datacenter ID after retry. Capture the requested target classification before connecting so later UI selection does not change special-target exclusion; skip unknown hosts instead of guessing. Keep cancellation at the existing subscription boundary and reject late writes after user-scope logout. Cover this through the real orchestrator subscriber with controlled connection events; leave configuration manager files unchanged when this existing path suffices.

## Store projections are not screen requirements

One repository model may back distinct UI projections. Define an exhaustive, mutually-exclusive partition when the **current** design actually surfaces both; don't turn storage knowledge into a screen section.

At the audited iosapp head, `FavouriteModel` stores ordinary favourites and pinned nodes. `IPInfoViewModel` writes both `pinnedIp` and `pinnedNodeHostname`, while a normal favourite writes neither:

- Pinned projection: `pinnedIp != nil || pinnedNodeHostname != nil` (defensive for partial legacy data).
- Favourite projection: both fields are `nil`.

A newer PERSONAL frame removed PINNED IP and introduced BUILD A PLAN. Product later defined Build a Plan as nodes under à-la-carte locations: derive it from `session.alc.contains(location.shortName)` plus `ServerProviding`, with no new store. This projection is not pinned data; its accessible nodes use normal status+heart. Preserve the pin partition as source knowledge, but do not implement a visible pinned section. If pinned rows reappear, they intentionally have no heart. Pin creation/clearing and Build-a-Plan purchase UI are separate capabilities from these read projections.

## Expansion state

For ALL, hold expanded location IDs in its presentation-owned view model, not persisted domain models or positional indices. The location item exposes the derived disclosure state. Rebuild the flat visible-item array after toggling; do not use `withAnimation` for expansion/collapse unless the owner changes the current no-animation requirement. Preserve existing expanded IDs through sort and inventory updates and prune removed locations.

Keep disclosure chrome literal. The latest full-size Mobile frame resolves location disclosure to `+` collapsed and `−` expanded; expose the same state through accessibility. A location row's badge is `datacenters.count`; the ALL scope badge is unique `locations.count`. Expanded ALL children use indentation plus a vertical hierarchy guide.

## Heterogeneous hierarchies

`OutlineGroup` wants one uniform recursive child key path. Neo list hierarchies are usually heterogeneous — PERSONAL sections may contain nodes, static IPs, or custom configs, while ALL contains `LocationModel`s whose children are Nodes, each with different row chrome. Forcing that into one recursive node type produces an enum payload every row must unwrap. Prefer explicit nested `ForEach` levels plus a shared row *style* (a modifier), not one view with a mode flag.

## Filtering

Filter the data in the view model so `ForEach` renders fewer rows. Do not render everything and apply `.opacity` / `.hidden` — that defeats `LazyVStack` and keeps offscreen work alive.

## Design supersession and unresolved controls

Newest frames own. Reconcile superseded details across status, region map, component tree, capabilities, PR plan, verification, and execution log — not just the screenshot description.

- If a newer frame **removes** a control, remove it from the active MVP component tree, capabilities, and tests. If an even newer target-platform frame restores the control while its behavior remains owner-deferred, restore only literal View chrome and keep it inert—do not resurrect VMs, routes, preference writes, or behavior tests.
- If a current frame includes a control whose behavior is undefined (for example search/sliders), the literal MVP may render it as an inert accessible CTA: no VM, filtering, routes, loading state, or preference writes.
- If a new section label has no source string, search by label first, then re-sweep by product concept once the owner explains it. BUILD A PLAN had no display-string match, but its entitlement projection already existed as `session.alc` matched to `LocationModel.shortName`; only purchase UI/routes remained absent.
- Treat screenshot duplication as an anomaly until confirmed, then remove the anomaly note when a newer frame resolves it. A data-driven `ForEach` renders each unique domain id once.

For visual indicators whose backing is unsettled, keep shared VMs semantic and platform-neutral: VM exposes an enum, View maps enum → `Color`. Never pass SwiftUI `Color` through the shared layer or put thresholds in the View. If semantics/thresholds are unknown, allow `.unknown`/hidden rather than inventing production mapping; mocks may still exercise design-frame colours.

Deferring chrome does not defer behavior. Missing maintenance chrome is acceptable only if selection still routes through existing access/maintenance policy and tests prove it. Conversely, when a newer Free/Pro design resolves premium chrome, encode it exactly (`PRO` only vs status+heart) and stop describing it as deferred.

## Live reordering and custom drag gestures

- Handle-driven live reordering: keep the recognizer's source identity and layout fixed and project displaced-row offsets from frozen initial geometry. Compare the lifted row's centre with neighbours' projected centres, process every crossed slot, and never feed animated frame positions back into the active session. Persist only the final preview on release. Test variable heights, leaps, reversal, unchanged/cancelled/stale release and per-slot feedback.
- Inject the existing haptic capability into the view model; when the model is shared, audit its transitive tvOS source membership (iOS membership doesn't imply tvOS). `.light` is the lightest impact; `.soft` is a different feel.
- Long-press + drag sequences: `@GestureState` resets on both success and cancellation, with no documented ordering against `onChange`. Use it only for transient visibility; keep the release session until `onEnded` or a fresh `.first(true)` press, and explicitly invalidate on scene/layout/order interruption. Test the production release/cancel path against preferences (setting a test-local optional to nil is not cancellation coverage). Physical hold/scroll arbitration stays a separate device check.

## Indicator visibility and merge audits

- When a new row-indicator preference replaces only one presentation kind, keep the existing visibility gate for the other kinds. A blanket `showsIndicator: true` can expose hidden server-load values; dispatch visibility by semantic indicator kind and add a hidden-load regression assertion.
- When merging list styling into a settings feature, audit cleanly merged tests as well as conflict hunks: a target-side extraction of accessibility helpers into a shared harness can leave source-added tests calling removed private helpers. Update every caller, delete the orphan duplicate helper, and reject newly introduced duplicate PBX memberships without flagging unchanged pre-existing ones.

## Platform split

List construction is View-layer, therefore per-platform (ND-008). tvOS writes its own `ForEach`es for the focus engine over the *same* view model and the *same* id type. The tree/item model is shared; the list construction is not.
