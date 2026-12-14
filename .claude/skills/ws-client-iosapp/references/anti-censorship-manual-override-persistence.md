# Anti-Censorship manual override persistence

Use when an iOS user reports that an Amnezia/Anti-Censorship preset or toggle changes after relaunch, login, foregrounding, or session refresh.

## Required lifecycle trace

Trace both the user-owned and session-owned paths before calling this a generic UserDefaults failure:

1. Anti-Censorship UI/ViewModel selects a preset or toggle.
2. `AntiCensorshipRepository` updates its subjects and persists the selection.
3. App startup invokes `SessionManager.keepSessionUpdated()`.
4. `UserSessionRepository.syncSession()` loads the stored session; the subsequent remote session refresh calls the same update path.
5. `UserSessionRepository.update(session:)` passes `inventory.amneziawgConfigId` to the Anti-Censorship repository.
6. If session-driven preset application reuses the public user-selection setter, it can update the subject and persist the server preset over the user's saved preset.

A setting that is visibly saved before relaunch but changes only after session bootstrap is therefore usually **saved successfully, then overwritten**, not lost during serialization.

## Product contract

Anti-Censorship has two modes of ownership:

- **Automatic / never manually configured:** the session-provided Amnezia preset may auto-enable Anti-Censorship and select the matching preset.
- **Manually configured:** the user's toggle state and selected preset must survive app relaunch and session refresh; automatic session selection is bypassed.

Do not infer manual ownership from the mere presence of a persisted preset. Automatic session selection also persists a preset. The ownership state must be represented separately and durably.

When changing this path, preserve the automatic behavior for censored-country users while preventing stored-session bootstrap and later remote refreshes from overwriting manual choices. Keep the implementation narrow; do not add synchronization unless the production call graph proves overlap.

**Implemented shape (MR !1523, fixes #1155):** a persisted `antiCensorshipManuallyConfigured` flag in `SharedKeys`/`Preferences`, set only by the user-facing setters (`setUseProtocolTweaks`, `setWgParameter`). `setSessionWgParameter()` still records the session key (so a later automatic enable can use it) but guards its auto-enable/auto-select behind `!isAntiCensorshipManuallyConfigured()`. The previous public-setter bodies became private `applyUseProtocolTweaks`/`applyWgParameter` helpers so automatic paths (session bootstrap, the `updateSelectedWgParam()` refresh fallback) write state without marking the feature manually configured. Reuse this flag rather than inventing a second ownership signal. New `Preferences` protocol requirements must be added to `MockPreferences` in the same commit or `UnitTest` breaks at test-target compile while both app builds stay green.

## Evidence discipline

A summarized customer debug log may show:

- the user selecting preset J;
- later cold-start sequences;
- the effective protocol returning to manual UDP;
- no explicit post-launch line naming the displayed preset.

Do not say the log directly proves a J→G transition unless it names G after relaunch. Attribute the visible preset transition to the user's reproduction, and use source/lifecycle evidence to explain how the session preset can overwrite the manual choice.

## Recent-change attribution across client and backend

When asked whether a recent change caused the symptom, separate the **client mechanism** from the **server-side trigger** instead of naming whichever commit is newest:

1. Use `git blame`, `git log -S`, and before/after source to find when session application became destructive. In this path, moving `setWgParameter(withId:)` outside the `useProtocolTweaks == false` branch changes a one-time automatic default into an unconditional overwrite of an already-manual selection.
2. Verify the behavior on the exact shipped release branch, not only `main`. A later UI/view-model refresh change may make the selected value visible immediately without causing the cold-start overwrite.
3. The server recommendation (`amneziawg_config_id`) can change on any Session/Inventory response without an app release. That can expose an older client ownership bug. Don't attribute timing to a backend change without confirmation from the backend team.
4. Report the two layers explicitly: **direct cause** = client persists an advisory session recommendation over manual state; **recent trigger** = a changed server recommendation, once confirmed.

The durable lesson: a randomized or otherwise mutable server recommendation must remain advisory after the user has taken manual ownership. Tests should use distinct manual and session values so accidental equality cannot hide the overwrite.

## Regression gates

At minimum, cover:

1. Manual preset J + stored/session preset G + cold launch → J remains selected and active.
2. Manual preset J + later remote session refresh with G → J remains selected and active.
3. Manually disabled Anti-Censorship + session preset present → it remains disabled.
4. Never-manually-configured user + matching session preset → automatic enable/select still occurs.
5. Empty or unknown session preset preserves the documented automatic fallback without disturbing a manual selection.
6. Persisted manual-ownership state survives process recreation.

Exercise the real repository/preferences seam where practical. A mock that only checks setter calls can miss the destructive read→session update→write sequence.
