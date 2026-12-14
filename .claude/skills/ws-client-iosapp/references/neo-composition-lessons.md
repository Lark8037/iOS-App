# Neo composition lessons (post-Swinject)

Still-valid lessons from the Swinject retirement on `neo-5.0`. Ownership model: `neo-composition-ownership-simplification.md`. Per-executable roots: `neo-target-local-composition-roots.md`.

## Lifetimes and back-references

- Never link one runtime owner back to another with a strong reference. If a real cycle exists (VPN ↔ Session, Push → Session badge reset, process StoreKit → current receipt verifier), use one named provider in `Windscribe/App/Composition/Providers/` with a `resolve<Type>()` lookup, not a graph-to-graph link.
- A local `var x: T!` (IUO) captured by a closure is a strong capture box. If `x` later owns that closure, it retains itself. Capture the owner `weak`, or inject the dependency directly.
- `[unowned self]` is only safe when the owner provably outlives every holder of the closure. A root-owned SwiftUI capability may use `[unowned self] in self.userScope...` (the root lives for the process). Plain strong `self` there creates `IOSCompositionRoot → HostingControllerFactory → capability → closure → IOSCompositionRoot`.
- Never give an async-retained child (Wi-Fi, protocol, credential tasks, publishers, timers) an `unowned` closure back into a rotating owner. After logout the child can fire into a freed owner: a use-after-free that kills the process, not an assertion.
- Tear down monitors, tasks, notification observers, publishers, and timers explicitly before asserting the old `UserScope` released. Fix Combine `sink { self... }` cycles in the repository itself.

## Crash signature: `unowned` closure → unit-test runner exit

`UnitTest` builds and links, many XCTest cases pass, then a large unrelated list of Swift Testing failures appears (or `Early unexpected exit, operation never finished bootstrapping` / `test runner crashed before establishing connection`). Treat it as a test-process exit, not a hundred real failures. Find the last completed test output in the trace, then audit newly added `unowned` owner callbacks, detached tasks, monitor handlers, and timers. Don't patch the listed suites. Fix the lifetime edge and get a fresh exact-head pipeline.

## Inert `@Entry` defaults

SwiftUI can initialize environment keys while the unit-test host boots, before the root installs real capabilities. A `fatalError`/`preconditionFailure` default crashes the runner. Every `@Entry` default must be inert and named for its role (e.g. `PreviewFavouritesEditor`); the shipping root installs the full capability bundle through `HostingControllerFactory`. Procedure: `neo-inert-environment-defaults.md`.

## Sendable

- A protocol inheriting `Sendable` doesn't make a mutable implementation thread-safe, and `@unchecked Sendable` is an assertion, not evidence. Don't add one to make composition compile.
- For mutable legacy repositories, make the new capability `@MainActor` and use an honest main-actor adapter. If there's no update source, add a real current-value signal at the owner and bridge it to `AsyncStream`; don't fake a one-shot stream.
- Existing `@unchecked Sendable` uses need a written exit condition. In plans, say "concurrency-boundary audit", not "Sendable-marking pass".

## PBX pitfalls

- Files aren't picked up from disk: add each to its `PBXGroup` and every intended `PBXSourcesBuildPhase` (iOS and tvOS for shared `UserScope`/provider files).
- `xcodeproj` can create a virtual group with `name` but no `path`; children then resolve under the parent folder and CI reports missing inputs even though membership looks right. Check every new `PBXFileReference#real_path` exists. Use the `xcode-project-file-edits` skill.
- If an `xcodeproj` round-trip normalizes unrelated text, restore and edit the PBX minimally.

## Swift init pitfall

Adding `let dependency: T? = nil` to a struct does not make `dependency:` usable in the synthesized memberwise initializer at explicit call sites. If composition or tests pass it, declare `init(..., dependency: T? = nil)`; otherwise CI reports `Extra argument 'dependency' in call`.
