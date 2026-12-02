# Hosted Settings-sheet tests and shared-runner UnitTest noise

## Rows inside a List in the Settings sheet

The shared `accessibility.element` walk (`NodeListCellViewTests.swift`) can fail to reach SwiftUI `List` rows inside `PreferencesPresentationView` + `DestinationFixture`, even after the screen has loaded. View Debug Log `log-entry-*` lookups timed out in two CI runs, including one with a retry loop. Prove async loading through a control outside the list, for example by waiting for a load-gated button such as `viewLog.share` to drop `.notEnabled`. Cover row content in pure formatter/view-model tests.

## Concurrent MR pipelines

When several `neo-5.0` MR pipelines run at once, the first `UnitTest` attempt often fails only in unrelated suites (traffic widget, repository, latency, Settings hub). One trace even listed a test that did not exist on that branch. Retry once per MR, serially. Treat a failure as real only if it repeats in the MR's own tests. Record the passing pipeline and SHA in the MR verification line.
