# Rebase collisions between legacy and Neo preference screens

Feature branches can be correct against their original base and become incomplete after rebasing when a screen has migrated from legacy UIKit/Combine code under `Windscribe/Modules/Preferences/` (still on `main`, deleted on `neo-5.0`) to Neo SwiftUI/Observation code under `Windscribe/Features/`.

## Detection

After every substantial rebase of a preference/UI feature branch:

1. Diff the rebased branch against current `origin/main`, not only against the pre-rebase branch head.
2. Search the shared entry/model case, display string, preference key, and action handler across both `Modules/Preferences/` and `Features/`.
3. Trace the live navigation route to determine which screen/view model is instantiated. Do not assume the file changed by the feature branch is still the active path.
4. Inspect every exhaustive `switch` over a shared entry enum. A new enum case may compile only because another rebased file already added placeholder handling, while the live handler still does nothing useful.

## Minimal adaptation pattern

When the active Neo screen needs a legacy-backed preference:

- Add only the needed read property to `PreferencesReading` and forward it in `LegacyPreferencesReader`.
- Add only the needed write method to `PreferencesWriting` and forward it in `LegacyPreferencesWriter`.
- Inject those protocol surfaces through SwiftUI environment composition; do not inject the broad legacy `Preferences` protocol into new feature code.
- Seed observable/local view-model state from the read surface.
- Include the new entry in the live view model's computed entries.
- Handle the field/menu action by updating local state and writing through the adapter. Updating local state matters when the writer has no observation stream to trigger a redraw.

## Regression proof

Add focused tests that prove observable behavior rather than adapter calls alone:

- stored value appears in the generated entry on initialization;
- the field action persists the new value;
- the generated entry reflects the new value after the action.

If adding a new test file to this explicit Xcode project, verify all four project links: `PBXFileReference`, `PBXBuildFile`, the test group, and the test target's Sources phase. Run `git diff --check`, confirm each new object ID has the expected reference count, and build/test the affected schemes locally (`xcodebuild` / `fastlane test`) before pushing.

## Delivery caveat

The repository's build/test gates may be merge-request-only. After pushing a branch, verify the live branch SHA, MR lookup, and exact-SHA pipelines separately. An empty MR lookup and empty pipeline list are distinct facts; do not describe a branch push as MR or CI verification.
