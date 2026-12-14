# Testing, CI, release, and nightly reconciliation

Use the live `.gitlab-ci.yml` and runner toolchain. CI pins `XCODE_VERSION` (`main` 26.6, `neo-5.0` 27.2 RC on 2026-12-02) and `fastlane test` runs `WindscribeTests` on `iPhone 17 Pro (26.5)`; README/AGENTS prose drifts, so CI wins. A local Mac with a newer Xcode can pass or fail differently from the runner: when a result depends on the toolchain, confirm on the exact-head MR pipeline.

- Lint, unit tests, iOS build and tvOS build (`LintCheck`, `UnitTest`, `Build-iOS`, `Build-tvOS`) run only in MR pipelines; branch push pipelines are `skipped` and scheduled deploy pipelines don't run the gates. Pair deploy evidence with prior exact-SHA MR-gate evidence.
- `WindscribeTests/WindscribeUnitTests.xctestplan` on neo-5.0 sets `parallelizable: false` and skips `ConcurrentDictionaryTest` and `IpRepositoryTests`; a green `UnitTest` proves nothing about those two.
- Simulators can't run Network Extensions; tunnel claims need a physical device (ask the device's owner first; see `docs/testing/README.md`).

## Local build and test first

Build the affected schemes (`xcodebuild -scheme Windscribe-Debug` / `WindscribeTV-Debug`, simulator destinations) and run the affected suites (`xcodebuild test -scheme WindscribeTests -only-testing:...` or `fastlane test`) before pushing. Write the test plan first per `docs/testing/`.

## Compile pitfalls that only `UnitTest` catches

- **Constructor drift after a merge.** After merging a newer target into an MR that adds initializer dependencies, scan every direct constructor in the merged tree, including target-added tests that merged without conflict. Supply the existing mock and recompile the test target.
- **Conformer sweep.** When extending a protocol, search all conformers across app, tvOS, tests, previews and `WindscribeTests/Mocks/**` before pushing. App and tvOS builds pass while `UnitTest` fails on a stale mock. Update all conformers in the same commit.
- **Test-only convenience extensions must match the fixture's static type.** If a fixture is declared as the protocol (`WireguardConfigRepository`), a private extension on the concrete `WireguardConfigRepositoryImpl` is invisible at the call site; CI reports a misleading `Missing argument for parameter ...`. Extend the protocol privately in the test target or use a private helper on the test case.
- **Get-only environment keys.** `EnvironmentValues.accessibilityReduceMotion` is get-only, so `.environment(\.accessibilityReduceMotion, true)` fails to compile. Test an explicit reduced-motion policy input instead; verify system sheet animation with the real OS setting.
- **Unregistered test files silently never run** while `UnitTest` stays green; see `xcode-target-membership-and-test-registration.md`. Localization assertions are limited by `LocalizationBridge`'s identity fallback; see `ui-localization-navigation.md`.
- In noisy Fastlane/Xcode traces, start at the final `Testing failed:` or `The following build commands failed:` block; ignore deprecation and concurrency warnings above it.

When a deliberately changed serialized format turns one exact-value test red, compare actual with expected first; if actual matches the approved format, update only the stale expectation (e.g. OpenVPN I-packets moving from `i1 "..."` to `<i1>...</i1>`).

## Hosted SwiftUI geometry checks

Make the test window key/visible, yield to layout, and use the shared harness's bounded `matching:` predicate to require a non-empty `accessibilityFrame`. Convert with `window.convert(element.accessibilityFrame, from: nil as UIWindow?)` then `view.convert(frame, from: window)`; converting through `window.screen.coordinateSpace` on a standalone `UIWindow(frame:)` can return zero while the raw frame is valid, and waiting longer won't help. At colored-to-black boundaries, fractional placement blends the seam pixel: verify border color separately and sample inside the panel rather than changing production geometry.

## Red-green proof

Prove red locally first: commit the tests alone, run them with `xcodebuild test -only-testing:` and confirm the failures are exactly the new expectations with the defect's wrong values (no compile break, no unrelated failures). Then add the fix and confirm green locally. When the requester wants CI evidence, and only when the requester asks for the push/MR: push the tests-only commit, open the Draft MR (the MR pipeline runs `UnitTest`), confirm the intended red, push the fix, confirm exact-head green, and record the red pipeline URL and SHA in the MR, since the project squashes on merge (ND-019). Use distinct manual-vs-session fixture values so accidental equality can't hide an overwrite, and include a recreate-the-repository test for persistence claims.

## Attributing a `UnitTest` failure

Four causes need different responses: real regression, test-target compile break, timing flake, or a process-level runner exit that makes Swift Testing report many unrelated failures.

1. Read the terminal `Failing tests:` block and final summary; an intermediate XCTest `0 failures` summary is not authoritative. If all XCTest cases pass and the process stops mid Swift Testing with a long unrelated failure list, suspect a process exit: inspect the last completed output and new lifetime edges (`unowned` callbacks, detached tasks, timers, monitors) before touching tests. See `neo-composition-lessons.md`.
2. Compare the failing test's subject with `git diff --name-only origin/<base>...HEAD`.
3. Check whether it passed on the previous head of the same MR.
4. Retry the same job at the unchanged SHA (state-changing; do it when the requester asked you to watch/fix CI):

   ```bash
   glab api -X POST "projects/ws%2Fclient%2Fiosapp/jobs/<JOB_ID>/retry"
   ```

   Green on retry with no tree change is evidence of nondeterminism; record both job IDs. Never push a no-op change to get a new pipeline.
5. If the retry fails on different unrelated tests, stop after two retries, report the jobs/tests, and leave the MR blocked unless the requester asks for more. Never patch unrelated code or CI config to get green.
6. `include_retried=true` returns every attempt under the same job name; report the newest job ID per name and use pipeline status as the aggregate.

Recent failures are not one cause; query them (`glab api "projects/ws%2Fclient%2Fiosapp/jobs?scope[]=failed&per_page=60"`) and read each trace. Known flake shape: a Combine `Future` + `Task` chain awaited by an `XCTestExpectation` with a short timeout while the mock emits via `DispatchQueue.main.async` (e.g. `EmergencyRepositoryTests`, `MockVPNManager.connectFromViewModel`) on a loaded runner.

`IOSCompositionRootTests.userScopeResetReplacesOnlyUserScope` fails intermittently with many `previous<Service> == nil` assertions under runner load, often alongside node-list and traffic timing tests. Check same-runner history for the same failure on unrelated heads before calling it a retain leak; removing render-heavy suites did not fix it, so compare against a controlled base-branch run and instrument which owner retains the old scope.

For shared MR branches, fetch and compare the remote head immediately before committing; integrate teammates' commits without force-pushing and validate the new exact-head pipeline.

## Mapping a build number to a commit

Build numbers are injected at archive time: `fastlane/Fastfile` uses `ENV["CI_PIPELINE_IID"]` as `build_number`. A TestFlight/App Store build number is therefore the project-scoped pipeline IID, not a job ID or global pipeline ID:

```bash
# build 1234 -> pipeline -> exact SHA and ref
glab api "projects/ws%2Fclient%2Fiosapp/pipelines?per_page=100" --paginate \
  | jq '.[] | select(.iid == 1234) | {id, iid, sha, ref, source, created_at}'
git log -1 --format='%H %s' <sha>
```

TestFlight logs also print a parser-stable `[DEPLOY_INFO] version=<version> build=<build>`. Compare the shipped SHA, not the branch tip, when attributing a regression.

## Release lanes

- Versions live only in `Config.xcconfig`. Only `release-*` refs strip `INTERNAL` and select the normal icon; normalize namespaced refs before matching.
- Scheduled deploy notifications trigger issue/MR reconciliation, not blind status moves; move an issue only when an MR actually fixes it, and only when the requester asks for issue edits.
- Before calling a Neo archive release-ready, check that Fastlane signing target/profile maps match the branch's targets (neo-5.0 removed SiriIntents while signing maps once still listed it).

### Apple TV TestFlight

- `WindscribeTV` embeds the shared `PacketTunnel` and `WireGuardTunnel`; identical bundle IDs don't make iOS profiles usable on tvOS.
- Match: `platform: "tvos"`, profiles `AppStore_<bundle-id>_tvos.mobileprovision`, env `sigh_<bundle-id>_appstore_tvos_profile-name`. Pilot: `app_platform: "appletvos"`. Verified on Fastlane 2.227.1; recheck on upgrade.
- Override `MARKETING_VERSION` with `TV_MARKETING_VERSION` at archive time so extensions match the TV app; keep one build number and disable export-time renumbering.
- Don't sign SiriIntents/HomeWidget into the TV app. Missing tvOS profiles are a signing-admin bootstrap task; don't make CI Match writable or print signing material.
- New deploy jobs stay manual and out of MR pipelines. A lane is not authorization to upload or schedule. An unsigned `Build-tvOS` does not prove signed export/upload.

### App Store release notes

Select the editable version with explicit `Spaceship::ConnectAPI::Platform::IOS` or `TV_OS`; test with identical version strings on both platforms. Require the version to exist and match; never create a release or fall back to the other platform. Update only `whats_new`, verify every locale, and make reruns skip already-matching locales. Writing real notes requires the release owner's approved text and request.

## Local Fastlane startup failures

- Read the deepest `LoadError`, not the final `NameError`: Fastlane 2.227.1 calls `UpdateChecker` in `ensure`, masking earlier load failures. Ruby 3.4 dropped `abbrev` from default gems while HighLine 2.0.3 requires it: add it to the bundle (`bundle _<locked bundler>_ add abbrev`), tell the requester about the Gemfile/lockfile change, and verify `bundle exec fastlane --version`.
- `Service key is empty` / `Could not receive latest API key from App Store Connect` is the retired Olympus service-key lookup, fixed in Fastlane 2.240.0 (fastlane #30199/#30206); a targeted update is justified.
- CI may invoke a bare `fastlane` whose version differs from `Gemfile.lock`; read the version from the job output.
