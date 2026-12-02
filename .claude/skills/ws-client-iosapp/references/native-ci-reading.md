# Reading native CI (UnitTest timeouts, restarts, flakes)

Use when the `UnitTest` job fails with `Timed out waiting...`, `condition()`, or `XCTWaiterResult(rawValue: 2)`, or the failing set changes between runs of the same SHA. Fetch traces with `glab api projects/:id/jobs/<job_id>/trace` (list jobs with `glab api projects/:id/pipelines/<id>/jobs`, newest attempt per job name).

## Reading the log

- xcbeautify doesn't list every executed test; totals can exceed the named entries by hundreds. A new suite missing from the log is unverified, not passed or failed. To prove it ran, grep for `Suite "<name>" started`, and compare totals with the previous run.
- Before blaming the runner, check whether the failing tests share a fixture readiness gate your change affects (exact subscriber counts). A new observer of an existing source breaks every test behind that gate.
- If the same SHA fails on a different set of unrelated timeout tests each run and the failures cluster within a fraction of a second, it's in-process test contention, not just an unstable runner. Stop after one retry, diagnose, and put a suite-wide fix in its own MR.

## Timeout triage procedure

1. Strip ANSI from the trace; list the `✖` lines and `file.swift:line: Expectation failed` lines.
2. **Rule out your own change first.** Fixtures often wait for an exact subscriber count per fake stream (`counts == [...]` inside a readiness `waitUntil`). A new view model observing the same providers raises those counts, so every test behind the gate times out. Grep the fixture for `subscriberCount` / `counts ==` and update it in the same MR.
3. Check clustering: parse each failure's `(N.NNN seconds)` and timestamp. Unrelated suites failing within ~0.1 s of each other, a few seconds into Swift Testing's `Test run started.` phase, means main-actor contention, not logic bugs.
4. Compare with other MRs into the same target: the same pattern on unrelated MRs confirms a suite-wide cause.
5. Swift Testing runs suites in parallel in one simulator process by default; short `waitUntil` deadlines, hosted SwiftUI window tests, and fixed-sleep "was released" checks starve each other. On `neo-5.0`, `WindscribeTests/WindscribeUnitTests.xctestplan` already sets `"parallelizable" : false`; check the target branch's plan before proposing it. Narrower option: a `.serialized` parent suite with sensitive suites nested via `extension` (sibling `.serialized` suites still run in parallel with each other).
6. Fix latent races that serialization exposes in the same CI-fix MR; accept only after exact-head unit tests pass twice in a row. Re-check the targeted tests on the dependent MR's first run; if one fails again, report it unresolved rather than retrying it away.

Don't estimate serial wall time by summing per-test durations from a contended parallel run; those are inflated. Quote the measured serial job duration.

## Latent races exposed by serial runs

- With the main queue idle, a fake that fires a `PassthroughSubject` from `DispatchQueue.main.async` without waiting for a subscriber can run before an off-main subscriber (`Task`/`Future` chain) attaches, dropping every value and the completion; the test hangs to its timeout.
- Fix in the fake with a demand-aware publisher delivered on main, e.g. `states.publisher.setFailureType(to: Error.self).receive(on: DispatchQueue.main)` or `Fail<T, Error>(error:).receive(on: DispatchQueue.main)`. No production change.
- A previously stable test failing once after serialization points to such an ordering race, not the runner.

## Test-process restart signature

- More than one `Test Suite 'Selected tests' started` means xcodebuild relaunched the test process. The failing test's log stops mid-suite, ~20–30 s of silence, then the run resumes at the next test. That's a crash or hang of the test host, not a deadline timeout; `Failing tests:` lists the test with no `Expectation failed` line.
- The trace doesn't say crash vs hang; the `.xcresult` holds it but CI doesn't upload it. Say the cause is unconfirmed, or reproduce locally with `fastlane test` / `xcodebuild test` on a simulator and inspect the `.xcresult`.
- A large unrelated failure list after XCTest passed can be a process exit from an unsafe `unowned` capture; see `neo-composition-lessons.md`.

## Test-design advice (avoids these failures)

- Fake `AsyncStream` sources must fan out to all subscribers (store an array of continuations). Sibling view models observe the same source; a single stored continuation feeds only the last one.
- Keep fixture sources separate per protocol, as production composition does. Reusing one fake for two protocols injects data the real graph never has.
- Inject time-based behavior (debounce durations) through the initializer so tests pass `.zero`, plus one explicit debounce scenario.
- When a failure comes from a fake, fix the fake and say so; never change production code to satisfy a fake.

## Pitfalls

- One retry is enough to see whether the failing set moves; then diagnose.
- Don't lengthen individual deadlines in a feature MR to hide contention.
- A hosted-UI lookup failure whose captured hierarchy already contains the identifier means the element arrived late, not that the view is wrong.
- One green run is not proof of a suite-wide fix; retry the exact head once.
- A background watcher must confirm the retry job ID exists before reporting a retry as running.
