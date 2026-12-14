# Live Apple DocC API verification

Use this reference when an iOS/tvOS plan or review makes a current API-availability, declaration, or platform-support claim. Prefer Apple's machine-readable DocC data over blogs or remembered SDK knowledge.

## Machine-readable endpoint

An Apple documentation page such as:

`https://developer.apple.com/documentation/swiftui/view/glasseffect(_:in:)`

has DocC JSON at:

`https://developer.apple.com/tutorials/data/documentation/swiftui/view/glasseffect(_:in:).json`

The HTML page is mainly an app shell; the JSON carries the authoritative structured content.

Inspect:

- `metadata.title`
- `metadata.platforms[]`: `name`, `introducedAt`, `deprecated`, `unavailable`, `beta`
- `abstract[]`
- `primaryContentSections[]` where `kind == "declarations"`; join each declaration's token `text`
- related identifiers only as discovery leads; verify each destination independently

For Markdown links whose Apple path contains `(` or `)`, percent-encode them (`%28`, `%29`) so the link parser does not terminate the URL early.

## Verification discipline

1. Verify the project's live deployment target and active Xcode/SDK separately. API introduction does not raise the deployment floor automatically; it creates an availability/fallback requirement.
2. Fetch the Apple DocC JSON for every cited API, not just one representative symbol.
3. Record the check date and exact introduction version in the plan/reference.
4. Use `if #available(...)` around new APIs and define the older-OS behavior explicitly.
5. Verify linked Apple page URLs return successfully after percent encoding.
6. Recheck at implementation/review head because SDK availability and beta status can change.

## Liquid Glass example

At the 2026-08-05 check, Apple DocC metadata reported iOS 26.0 introduction for:

- `View.glassEffect(_:in:)`
- `GlassEffectContainer`
- `PrimitiveButtonStyle.glass`
- `PrimitiveButtonStyle.glassProminent`
- `Glass.interactive(_:)`
- `View.glassEffectID(_:in:)`

For a project with an iOS 18 floor, the correct conclusion is **native Liquid Glass on iOS 26+ plus a defined iOS 18–25 fallback**, not “raise the floor” and not “the API is unavailable.” Reverify these values against the active SDK before coding.

## Accessibility environment testability

Verify getter/setter declarations before overriding an accessibility environment value in tests. `EnvironmentValues.accessibilityReduceTransparency` is get-only (Apple DocC and Xcode 26.6); `.environment(\.accessibilityReduceTransparency, true)` does not compile. Keep the real environment read in the View boundary and pass the observed Boolean into the production fallback renderer; test that renderer directly without mutating global simulator settings or creating a test-only environment key. Do not infer writability from other environment properties.

For custom glass, use `ImageRenderer` pixel assertions only for authored tint/rim/opaque-fallback layers. It does not establish native Liquid Glass/backdrop/Metal fidelity. Require a real simulator/device capture for visual approval, and verify the CI artifact retrieval path before promising screenshots or adding attachments.

## Pitfalls

- Do not cite a marketing/WWDC page as the sole source for an exact declaration or availability version when DocC metadata exists.
- Do not infer availability from whether the current branch happens to use an API.
- Do not paste unencoded signature URLs into Markdown and assume they remain clickable.
- Do not turn a one-time availability check into a permanent claim; stamp and reverify it.
