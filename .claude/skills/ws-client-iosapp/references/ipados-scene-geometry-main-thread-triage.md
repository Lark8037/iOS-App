# iPadOS scene geometry versus main-thread stall triage

Use when an iPad app appears shifted, mostly off-screen, retains a floating-window layout, or repairs itself after an unrelated network/session refresh.

## Do not equate a delayed visual correction with a main-thread blockage

Classify the symptom first:

- A true main-thread stall normally freezes touches, animation, and scene callbacks. A foreground stall lasting tens of seconds risks a watchdog termination.
- A stale geometry/layout state can remain interactive but visibly displaced, clipped, or proportioned for an old window size.
- A later data reload or network/session update may trigger the next layout pass and make the UI “repair itself”; that event is a redraw trigger, not necessarily the cause.
- Logs from background queues can continue during a main-thread stall, so background log activity alone does not disprove one. Main-thread scene callbacks, touch responsiveness, watchdog evidence, and signposts are stronger evidence.

Before attributing a stall, trace the synchronous foreground path. In current iosapp architecture:

`SceneDelegate.sceneDidBecomeActive` → `SceneLifecycleHandler.handleDidBecomeActive` → `LifecycleManager.appEnteredForeground`.

The lifecycle manager launches NetworkExtension/session work in async tasks. File logging is queued on a utility queue. `getGeneralConnectError()` holds its lock only for state changes and awaits NetworkExtension operations; repeated “Skipping concurrent…” records indicate one lookup is still in flight, not that every caller is holding the main thread. Coalesce that lookup/log noise separately, but do not call it a UI root cause without a main-thread sample.

## Current layout hazard in MainViewController

`MainViewController` exists only on `main`; `neo-5.0` replaced the iOS main screen with SwiftUI under `Windscribe/Features/Home/iOS`, so this section applies to `main` fixes.

The main screen is a four-page horizontal scroll view:

- `contentSize.width` is manually set to `view width × 4`.
- page offsets are manually calculated as `view.frame.width × selected index`.
- normal geometry changes are repaired in `viewWillTransition(to:with:)`, which also redraws custom layers.
- there is no general `viewDidLayoutSubviews` size-change reconciliation.

The active-transition fix from issue `#1014` correctly handles floating ↔ full-screen changes when UIKit delivers `viewWillTransition`. It may not cover a size/orientation/Stage Manager transition completed while the scene is locked, backgrounded, or inactive. If that callback is missed, Auto Layout can update widths while the old horizontal offset remains, leaving only a narrow slice visible. A later table/session refresh can force layout and mask the mechanism.

## Bounded self-healing fix

Prefer idempotent layout repair over manually moving the `UIWindow`:

1. In `viewDidLayoutSubviews`, track the last nonzero `view.bounds.size`.
2. When width changes, update scroll content width and restore the offset from the selected tab using the **new** width.
3. Redraw width-dependent custom layers (header path, flags, selection gradient).
4. On scene activation, request `setNeedsLayout()` / `layoutIfNeeded()` against UIKit’s current scene bounds; do not assign a custom window frame.
5. Keep `viewWillTransition` for animated transitions, but make correctness independent of that callback.
6. Avoid animated offset restoration during geometry repair; animation can expose an intermediate wrong page and complicate re-entrancy.

Preserve the selected tab rather than always resetting to the first page unless product behavior explicitly requires a reset.

### Preserve transient modes, especially Search

Do not treat a non-page selection as permission to skip geometry repair. A review of the scene-resize fix caught a concrete regression hazard: returning from the `.startSearch` switch branch left the old content width/offset untouched whenever Search was active.

For the current main screen:

- use `listSelectionView.viewModel.selectedAction.value` as the selection source of truth during reconciliation; `selectedHeaderViewTab` and `lastSelectedHeaderViewTab` are navigation helpers and can diverge across Search show/dismiss transitions;
- map `.all` and `.startSearch` together to page index `0`; identical cases should share one branch, and this obvious mapping does not need an in-tree comment;
- still update `contentSize`, restore page-zero offset with the new width, and redraw width-dependent layers;
- do **not** change or re-send the active Search selection merely to repair geometry—the layout fix must preserve the mode;
- verify resize/background recovery while Search is open, then dismiss Search and confirm the previous tab restores correctly.

General review rule: enumerate transient UI modes (Search, editing, overlays, presented sheets) before using `return` in a state switch. A branch that avoids one side effect can accidentally skip the invariant the helper exists to restore.

## Keep the UI fix isolated

When the source issue combines a displaced iPad UI with VPN/network failures, do not let the shared report broaden the MR:

- create a UI-only branch from current `main` and touch only scene/window/main-view layout paths;
- use `Relates to #<issue>` rather than closing a still-open mixed-scope issue;
- state explicitly that VPN, WireGuard, IKEv2, and failover behavior are unchanged;
- run a changed-path assertion before committing so connection code cannot enter the MR accidentally;
- give QA a scene-focused matrix: lock/background, landscape, selected page retention, floating/full-screen, Stage Manager/Split View, and Light/Dark mode;
- require device QA for the original geometry flow even when compile/unit CI is green.

This is also a useful review boundary: a later VPN fix should be a separate MR with its own evidence and acceptance path.

## Privacy-safe diagnostics

For a diagnostic build, record:

- scene phase and callback name;
- `Thread.isMainThread`;
- window, root-view, and main-view sizes (not screen coordinates if unnecessary);
- safe-area insets, interface orientation, and size classes;
- selected tab, scroll content size, and content offset;
- elapsed duration between scene callback entry/exit and layout passes;
- whether Stage Manager, Split View/Slide Over, or an external display is active when the OS exposes that safely.

Use `os_signpost` or a main-queue heartbeat to prove stalls; define a threshold (for example, >500 ms) and correlate it with scene/layout events. Do not log SSIDs, account identifiers, or window content.

## Decisive evidence

A screen recording should show whether:

- the entire system-managed window moves (favor Stage Manager/scene geometry), or
- only Windscribe content/pages are shifted inside a correctly placed window (favor stale child layout/content offset).

Also capture whether touch input and animation remain responsive. Without that distinction, “mostly off-screen” is insufficient to diagnose main-thread blockage.
