# Inert SwiftUI environment defaults

Use this procedure when replacing resolver-backed or fail-fast `@Entry` defaults with preview/test-safe implementations during composition cleanup.

## Source-first inventory

1. Read `Windscribe/App/Environment+Dependencies.swift` and extract every `@Entry` property and existential protocol.
2. Open each protocol declaration in the current branch. Do not infer requirements from adapters, mocks, or protocol names.
3. Record requirements that affect conformance:
   - `Sendable` inheritance
   - protocol- or member-level `@MainActor`
   - `AnyObject`
   - async/throwing signatures
   - external parameter labels
   - non-optional return types
   - protocol-extension defaults that make a requirement optional to implement
4. Inspect constructors and enum cases for non-optional return values such as `ProtocolPort`, `ConfigurationState`, and `AppNetwork`. If a type comes from a binary dependency, identify constructor shape from current compiling call sites and flag it for compiler confirmation.

## Implementation rules

- Every default must be inert: no resolver lookup, persistence, singleton state, notification prompt, device attestation, network call, StoreKit listener, VPN action, file mutation, or production service construction.
- Do not use a fail-fast expression as the `@Entry` initializer. SwiftUI and the XCTest host can initialize environment keys before the application composition root runs; `fatalError`/`preconditionFailure` there crashes the runner before tests bootstrap. Required operations may throw a dedicated preview-unavailable error when invoked, but constructing and reading the default itself must remain safe.
- Use stateless structs for `Sendable` protocols. Use a class only when the protocol is `AnyObject` or identity is part of the contract.
- Preserve actor annotations exactly. For an `@MainActor` protocol used as an `@Entry` default, follow the repository's established `nonisolated init()` pattern so constructing the inert value does not require a main-actor hop.
- Read surfaces return empty arrays, `nil`, `false`, zero, or a harmless domain default.
- Write/command surfaces are no-ops.
- Async streams should finish immediately when an initial value is not required for preview correctness. This avoids retained continuations and process-global preview state.
- Throwing `Void` operations may succeed as no-ops. For required return values that cannot be honestly synthesized, throw one small preview-unavailable error. Use a domain-defined unsupported error where the protocol explicitly documents one, such as device attestation.
- Do not use `fatalError`, `preconditionFailure`, force unwraps, or production constructors in a preview fallback.
- Existing inert implementations may be reused, but confirm they do not render or construct a production service indirectly. A stricter inert router may return `EmptyView` instead of a shipping screen.

## Complete-default verification

Compare the original and proposed `@Entry` names mechanically:

- equal entry counts
- no missing or extra names
- no `fatalError` / `preconditionFailure`
- no resolver, assembler, or Swinject references
- no production adapters (`Legacy*`) or process singletons
- no DeviceCheck, StoreKit, VPN, persistence, or notification production construction

Build the affected schemes locally with Xcode/`xcodebuild` (iOS and tvOS) and run the unit tests (`fastlane test`): parse-only checks cannot prove protocol conformance, actor isolation, macro expansion, binary-framework constructors, or strict-concurrency behavior.

## Delivery without repository mutation

When asked for a proposal only, write one complete replacement source file in the session scratchpad, verify the repository worktree was not changed by the task, and return:

- the exact path
- coverage count for all `@Entry` defaults
- any constructor, actor-isolation, macro, or toolchain uncertainties
