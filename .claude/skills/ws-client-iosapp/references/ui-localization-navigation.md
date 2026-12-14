# UI, localization, sections, and navigation

`MainViewController` and its `ViewControllers/MainViewController/**` components exist only on `main`; on `neo-5.0` the iOS Home screen is SwiftUI under `Windscribe/Features/Home/iOS`. The legacy-main-screen notes below apply to `main`.

Copy lives in `TextsAsset` (see the windscribe-neo-architecture skill for the Neo UI copy rule).

Trace displayed values, not just source literals. A raw selected `fieldKey` such as `Auto` can bypass localized `MenuOption.title` even when string tables contain the key. Audit `.localized`/bridge/`NSLocalizedString` through every locale bundle; preserve format placeholders and append conventions.

## Single-string wrong-language regressions

When one label is in a different language while the surrounding UI is correctly localized, test source/build provenance before diagnosing language selection:

1. Trace the rendered view to its `TextsAsset`/key and confirm whether the property is computed or cached.
2. Inspect that exact key in the selected locale, search the unexpected translated literal across all locale files, and check for duplicate keys.
3. Follow the key through Git history and prior issues/MRs. A foreign-language literal in the selected locale explains a one-string mismatch without any bundle-routing defect.
4. Compare the corrected source against the exact affected app version/build, release branch/tag, and deployment evidence. A fix merged and QA-verified in TestFlight is not proof it reached the public tvOS binary; missing tags or deploy jobs are signals, not release proof.
5. Require the version and build number shown by the affected app. If it predates the fix, treat this as an old-binary/release-gap report. If it includes the fix, inspect the packaged `.app/<locale>.lproj/Localizable.strings` from that exact artifact before changing code.

A deterministic lookup from one selected bundle cannot ordinarily return just one other locale's value unless the selected locale resource or packaged artifact contains that value. Do not patch `LanguageManager` or bundle selection merely because the symptom mentions two languages.

## Feature-title copy corrections without changing action labels

A feature title and its primary action can intentionally share the same visible word while still requiring different localization assets. For a request such as changing an Emergency Connect modal title from `Connect` to `Emergency Connect` while leaving the CTA as `Connect`:

1. Trace every active renderer before editing. During the legacy/Neo overlap, the same modal may exist under both `Windscribe/Modules/**` and `Windscribe/Features/**`; update both title sites on `main` when both ship from the normal release line, and leave their button-state mappings untouched.
2. Add a dedicated semantic `TextsAsset` member (for example, a feature title under `TextsAsset.Welcome`) rather than repurposing the generic `connect` asset. This prevents a title correction from silently changing Connect buttons elsewhere.
3. Compare `Languages.allCases` raw values with `Windscribe/Supporting Files/Localization/*.lproj`; require exact set equality before claiming every supported language is covered.
4. Search for an existing standalone key first. If it is absent but a longer key already contains the approved term (for example, `Emergency Connect On`), derive each title from that locale's existing terminology rather than inventing a fresh translation. A useful mechanical consistency check is that each non-English title value is a non-empty substring of the existing longer value.
5. Add the standalone key exactly once to every supported locale, including `en.lproj` when the requester explicitly requires every supported language even though English normally falls back to the source key.
6. Verify the title asset is used only at the intended title sites, the CTA still returns the generic `TextsAsset.connect`/`disconnect`, `git diff --check` passes, and every locale has exactly one non-empty key. Build the affected schemes locally with Xcode and run SwiftLint before relying on the exact-head MR gates.

This is a bounded copy fix: do not broaden it into language-manager changes, localization-bridge tests, or unrelated translation cleanup.

## Localizing a partially-untranslated label (`.localized` scope discipline)

When a single label shows an untranslated English literal, localize **that literal's origin**, not whatever string happened to reach the view. `LocalizationBridge.service.localizedString` is a plain key lookup with identity fallback, so applying `.localized` to a value that can hold user- or carrier-controlled text silently translates any value colliding with a string key.

Review sequence:

1. Find the literal's producer, not just the display site. Scar: `ConnectivityManagerImpl.getCellularNetworkName()` hard-returns `"Cellular"` because the carrier-name API was deprecated in iOS 16; the main-screen label flowed from `AppNetwork.name` via `MainViewController+Connection.setNetworkSsid()` → `WifiInfoView.updateWifiName`.
2. Check for an existing `TextsAsset` accessor before adding a computed property. `TextsAsset.cellular` (`Constants/UIConstants/UIConstants+Text.swift`) already wraps `"Cellular".localized`, making a new model-level `localizedName` redundant.
3. Confirm the key exists in every `Windscribe/Supporting Files/Localization/*.lproj/Localizable.strings`. A missing `en.lproj` entry is normal — `NSLocalizedString` returns the key.
4. **Audit key collisions before accepting a broad `.localized`.** Enumerate short single-word keys in a non-English table and test them as plausible user values. Real collisions for Wi-Fi SSIDs: `Free`, `Auto`, `Custom`, `Connect`, `Pro`, `General`, `Status`, `Port`, `Email`, `Support`. Prefer a `switch` on the discriminator (e.g. `networkType`) returning the localized asset only for the synthetic case and passing other values through untouched.
5. Verify the raw value stays available for identity/logic. Network `name`/`SSID` is the `WifiNetwork` primary key and is compared in `WifiInfoView` tap handlers, `ConnectionViewModel`, `WifiManager`, and `MainViewModelImpl`. Translating a displayed value must never become translating a stored key.
6. Check refresh-on-language-change end to end and keep ownership at the narrowest UI boundary. `WSUIViewController.viewWillAppear()` does call `setupLocalized()`, and `MainViewController.setupLocalized()` still calls `viewModel.updateSSID()` for the legacy SSID path; verify this live rather than assuming the hook is dead. However, do **not** add new parent-controller calls into child views merely because that hook exists. When a child already has an injected view model, inject `LanguageManager` into that view model, observe `activelanguage` there, and republish the view model's current render state through its existing or typed interface. Inspect guards and lifecycle between language selection and label assignment; a network lookup guarded by location authorization cannot refresh the unknown-network placeholder in the common no-SSID case.
7. Look for the mirror-image defect: stored English literals compared against localized strings. Scar: `VPNManagerImpl.getOnDemandRules()` compared `network.SSID == TextsAsset.cellular`, which never matches under a non-English locale, so the cellular on-demand disconnect rule was skipped and cellular fell into `ruleDisconnect.ssidMatch` with the Wi-Fi SSIDs. Report separately rather than bundling into a display-localization change — unless the human asks for it in the same pass.

### Runtime language changes on state-derived main-screen labels

A label that becomes correct only after connecting/disconnecting or another state transition usually has the right localization key but a stale rendered value. Trace both the language event and the state event: if the latter recomputes the text, the missing seam is a deterministic language refresh, not a translation-table edit.

For the legacy main screen:

1. Verify the existing lifecycle before changing it: `WSUIViewController.viewWillAppear()` invokes `setupLocalized()`. Preserve `MainViewController.setupLocalized() → viewModel.updateSSID()` when it still owns the legacy SSID refresh, but do not make new child behavior depend on the parent forwarding refresh calls.
2. Follow the repository's existing subview pattern (`LocationNameViewModelImpl`, `ServerInfoViewModel`): inject `LanguageManager` into each affected child view model, observe `activelanguage` there, and republish the current display state. This keeps `MainViewController` unaware of child rendering details and keeps `LanguageManager` out of the child view interface.
3. For the connection pill, have `ConnectionStateInfoViewModel` resend its current `statusSubject` value on a language event. The view's existing status pipeline then recomputes `ConnectionState.statusText`; do not expose the raw language subject to the view or add a second status renderer.
4. For unknown network, have `WifiInfoViewModel` publish the localized unknown-network label after a language event. The view applies that output only when explicit semantic state says the current label is the synthetic unknown placeholder. Track that state as a Boolean/enum, not by comparing `nameLabel.text` with `TextsAsset.NetworkSecurity.unknownNetwork`: after English → Spanish, stale `UNKNOWN NETWORK` no longer equals current `RED DESCONOCIDA`, and tap routing, blur behavior, and action visibility can be misclassified.
5. Keep known SSIDs raw. A language event updates only the synthetic unknown placeholder and must not translate or replace a real Wi-Fi name.
6. Regression tests should emit real `LanguageManager.activelanguage` events through the actual child view models, seed stale rendered text, and prove the normal view-model/view pipelines repair the unknown label and disconnected status without a VPN transition while preserving a known SSID. A test that calls a public `refreshLocalizedContent()` helper directly proves the discarded parent/view path, not the injected architecture.

Further rules for this pattern:

- Before refactoring an existing direct language subscription just to move ownership, compare the old and new event flows. If both call the same renderer with the same state, the change is behaviourally equivalent; don't present it as a bug fix.
- The connection pill is a bounded exception: its interface already exposes `activeLanguageSubject`. `ConnectionStateInfoViewModel.statusSubject` and upstream `VPNStateRepository.vpnInfo` can both be nil and `getStatus()` drops nil, so on a language event keep the localized `OFF` fallback when state is nil. Don't change `getStatus()`'s initial-emission contract in a localization MR without auditing every consumer.
- `CurrentValueSubject` emits immediately. Use `.dropFirst()` only when the initial render already comes from valid current state, and never blanket-apply it to a subscription that must repair a fallback while semantic state is still nil. If the injected manager already exposes the subject and the consumer only needs the change signal, expose that subject through the view-model interface (honest name such as `activeLanguageSubject`) instead of forwarding into a second relay; use a `PassthroughSubject` only for a genuinely transformed event.
- Tests drive the original language source and assert observable UI, not relay emission counts.

This is a narrow subview-view-model fix. Do not expand it into a new language manager, global relocalization bus, parent-controller child orchestration, or translation cleanup unless separate evidence requires that scope.

### Resolution pattern: split the two namespaces

`Fields` / `Fields.Values` (`Constants/UIConstants/UIConstants+Fields.swift`) holds **untranslated stored identities**; `TextsAsset` holds **rendered labels**. When a defect of this class is fixed, add the stored value as a `Fields.Values` constant and route every identity comparison and every producer through it, so that afterwards `TextsAsset.<x>` appears only where a label is displayed — that grep is the completion check. Applied for cellular: `Fields.Values.cellular` now backs `ConnectivityManagerImpl.getCellularNetworkName()`, both `VPNManagerImpl.getOnDemandRules()` comparisons, and both `ConnectionViewModel.isNetworkCellularWhileConnecting` overloads (which held bare `"Cellular"` literals).

### Auditing the whole class

Grep every `== TextsAsset.` / `!= TextsAsset.` plus bare literals for the same sentinels across `Windscribe`, `WindscribeTV`, and the extensions (~29 sites at the audited head), then classify each by resolving **both** sides to a producer:

- **Broken** — one side stored/raw, the other `.localized`. Fix.
- **Latent** — both sides raw literals; correct only by accident and breaks the moment someone adds `.localized`. Promote to a shared `Fields.Values` constant.
- **Safe** — both sides read the same `TextsAsset` accessor (status labels in `MainViewController+Status` and tvOS `MainViewController`, plan/email rows in `AccountScreen`/`AccountSettingsModel`, the tvOS enabled/disabled picker). Comparing display strings to decide behavior is fragile but not a defect; report as a cleanup candidate, do not change mid-task.

Check the `TextsAsset` member before assuming: some are plain constants, not localized (`static let openVPN = "OpenVPN"`), so those comparisons are safe. Likewise confirm no producer ever stores a localized sentinel — `unknownNetwork` comparisons are safe because the stored sentinel is `"Unknown"`, never `"Unknown Network"`.

Also catch values that are `.localized` **on assignment** and compared to a raw constant later. `connectionMode` in both `ConnectionSettingsViewModel` and the Neo `ConnectionScreenViewModel` is stored as `(mode ?? DefaultValues.connectionMode).localized` then tested against `Fields.Values.auto`, so Connected DNS row visibility is wrong in non-English. Do **not** fix inline: the same value feeds the menu's `currentOption` and `MenuEntryView.currentOptionTitle` matches on `fieldKey || title`, so unpicking it touches the menu contract. Split into its own MR.

### Testing localization in `WindscribeTests`

- In the test process `LocalizationBridge` falls back to `EmptyLocalizationService`, which returns the key verbatim. `XCTAssertEqual(x.localized, "<translation>")` is therefore vacuous unless a mock service is installed.
- `LocalizationBridge.setup()` has no reset/teardown, so an installed mock persists for the whole test process and makes such tests order-dependent. Assert the **mapping** (which asset/branch was chosen, raw value passed through unchanged) rather than translated output.
- `project.pbxproj` has no `PBXFileSystemSynchronizedRootGroup` entries; a new test file must be added to the `WindscribeTests` target explicitly or it silently never runs while `UnitTest` still reports success. Full four-edit recipe and verification checks: `references/xcode-target-membership-and-test-registration.md`. Before assuming `.localized` compiles everywhere, verify the touched file appears in the same `PBXSourcesBuildPhase` blocks as `LocalizationBridge.swift` — extensions and tvOS have their own phases.
- Minimum regression set for this class: synthetic case maps to the localized asset, a colliding user value passes through untouched, absent/`none` case stays `nil`, the stored identity is unchanged after reading the display property, and the `Fields.Values` constant is still the untranslated literal.
- For a narrow UIKit relocalization regression, instantiate the child view on `@MainActor`, inject the actual child view model with existing protocol mocks plus a controllable `LanguageManager`, seed stale rendered text, emit `activelanguage`, and wait for the normal publisher chain to update the view. Assert that the synthetic placeholder/status refreshes without a VPN transition and that a known raw SSID survives the same language event. Prefer a small suite in a semantically related test file that is already registered in `project.pbxproj` when that placement remains clear; otherwise create and explicitly register a dedicated file. Avoid a direct public refresh helper or global `LocalizationBridge` mock: the former bypasses the desired ownership boundary, while the latter leaks across the test process.

## Freeze terminal UI state during destructive transitions

When a confirmed destructive action replaces the app root (logout), keep the outgoing screen visually unchanged until replacement. Don't empty lists or hide rows in reaction to the disappearing session; those changes animate during the transition.

- On confirmation, stop the screen's bindings and disable interaction without changing appearance.
- Capture the session-derived state before clearing the session, and make every row/visibility computation read that frozen snapshot; cancelling observers is not enough when computed properties still read a live provider.
- SwiftUI `.task` observers: tie task identity to the terminal state so it cancels; keep guards inside async loops for in-flight events. Legacy Combine view models: cancel subscriptions at confirmation.
- Test a row that was visible and one that was hidden before logout; neither changes afterwards.

## Figma assets and fonts

- Read the issue's notes as well as its description: fonts, PDF icons, state fills and measurements are often attached only in notes. Fetch private uploads with `glab api` and keep supplied font/PDF bytes unchanged.
- Inspect actual PostScript names, weights and `OS/2.usWeightClass` before using SwiftUI `.custom`; an archive label is not proof of a separate face. If a weight is missing, check the requester's existing font archive before synthesizing one. Register fonts in all iOS build plists and the iOS resource phase, include licences, leave other targets unchanged. Font-name strings go in `FontsAsset`.
- Scope new image names under the owning screen's `ImagesAsset` namespace with dedicated asset names; don't replace shared legacy artwork. The iOS catalog is `Windscribe/Supporting Files/Images/Assets.xcassets` (verified on `neo-5.0`); resolve it through its `PBXFileReference`/`PBXGroup` paths, because an unreferenced sibling catalog can build fine while every new image is missing at runtime. Require the native bundle asset-loading test to pass.
- Inspect the PDF glyph, fill colours and alpha before mapping state or choosing template rendering: filenames can contradict the intended action, a 60%-alpha PDF must not get another 0.6 opacity, and multicolour artwork (opaque black contours under a white logo) must keep original rendering.
- Size padding from the bundled font's real line box, not its point size (Mona Sans at 18 pt is taller than 18 pt). Assert reference button/card heights directly and prove Dynamic Type expansion separately.
- Conflicting state labels or fixed Figma dimensions need owner clarification; don't silently assign states or clip adaptive content.
- For a resizable decorative divider with a raised centre, derive the curve from the supplied PDF, translate the centre with live width and extend only the ends; test phone and tablet widths, allowing Float rounding in `Path` assertions.
- Render an inner glow independently of a translucent fill; drive connected glow from the existing interpolated phase rather than a new timer.

SwiftUI section components are instantiated per section. Global action buttons inside a section body can duplicate; gate actions by owning section type. Preserve router ownership, focus/tvOS behavior, and accessibility.
