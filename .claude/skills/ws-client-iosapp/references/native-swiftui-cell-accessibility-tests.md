# Native hosted SwiftUI cell accessibility tests

## Preserve native control semantics

Do not apply `.accessibilityElement(children: .ignore)` to a normal `Button` merely to supply a custom label. Apple documents that this creates a new accessibility element with no initial properties. It can discard button/disabled traits and default activation even though touch handling still works. Prefer the native Button with explicit label/value/identifier modifiers. If a custom replacement element is genuinely required, its traits and actions must be implemented and tested explicitly.

Source: https://developer.apple.com/documentation/swiftui/accessibilitychildbehavior/ignore . The machine-readable DocC endpoint is `/tutorials/data/documentation/swiftui/accessibilitychildbehavior/ignore.json` on developer.apple.com; use it when the documentation page returns only a JavaScript shell.

## Build a real accessibility harness

1. Render through a retained UIHostingController in a visible test window. An image-rendering pass does not prove that accessibility nodes exist or activate.
2. Hosted simulator unit tests may need accessibility automation enabled before SwiftUI constructs its tree. AccessibilitySnapshot/KIF use `/usr/lib/libAccessibility.dylib` and `_AXSAutomationEnabled` / `_AXSSetAutomationEnabled`. When a narrow test-only helper is appropriate, resolve the library beneath `IPHONE_SIMULATOR_ROOT` when present, bind C `int` as Int32, preserve the prior value, and restore it and the prior key window with scoped cleanup. Fail visibly if activation cannot be established. Keep runtime APIs strictly in the test target and simulator compilation branch; never include this helper in app targets. Physical VoiceOver checks remain separate.
3. Walk `NSObject.accessibilityElements` arrays first, with indexed container APIs as a fallback. Also traverse UIView children. Deduplicate by object identity, bound depth, and guard the NSNotFound element-count sentinel.
4. SwiftUI AccessibilityNode proxies can implement the public `accessibilityIdentifier` getter without declaring `UIAccessibilityIdentification`. After the protocol-based read, guard `responds(to: NSSelectorFromString("accessibilityIdentifier"))` and read that known getter through KVC. Do not replace exact identifier matching with label matching merely to make tests pass.
5. Wait for the actual target element with a bounded condition, not a fixed number of Task.yield calls. On failure, log only the owned fixture's class/identifier/label tree. A hosting-view-only tree indicates missing activation/hosting; a populated tree with failed protocol casts indicates a proxy bridge issue.
6. Assert native button, selected and disabled traits; nonoverlapping minimum-sized frames; and actual `accessibilityActivate()` effects. A heart activation must emit only the favourite intent, and primary activation must emit only selection. Keep assertions while repairing the harness. These tests can expose production bugs after lookup starts working.

## Figma control regression coverage

- When replacing a UIKit-backed segmented picker with custom SwiftUI buttons, replace the native-control lookup test with exact-identifier AX activation rather than retaining a UISegmentedControl assertion. Verify selected traits, redraw/presentation lifetime, live count values, and unchanged content frames. Exercise both Reduce Motion states through real simulator/device settings; `EnvironmentValues.accessibilityReduceMotion` is get-only and cannot be overridden with `.environment(...)`.
- Share the simulator AX harness between cell and container suites instead of duplicating runtime activation and proxy traversal. Permit a bounded predicate on the matched object so tests wait for an updated selected trait or count value, not merely an already-existing identifier.
- Test visual surfaces separately from hit regions: a 40-point glass circle can sit within a 44-point Button. Preserve adaptive minimum badge dimensions when the font's real line box or a longer count exceeds the design reference.
- For small deterministic decorations, render the real cell at a fixed scale and measure the matching pixel bounds. This can prove a six-point load dot or a one-by-forty-point guide without production geometry probes; use a separate native host for AX interaction.

## Small-control rendering and glass

- Render isolated controls in a fixture that explicitly ignores safe areas, or locate their actual frame in a normally sized host. A 44-point UIWindow can still inherit a device safe area taller than its contents: matching window/host/image bounds do not prove the control is inside the sampled pixels. Inspect a real capture before changing production styling when every pixel assertion fails.
- Keep a visible Figma fill separate from the native glass tint when the design specifies both. Render decorative glass outside a disabled Button's subtree so disabled action state does not govern the decoration; retain genuine disabled accessibility/action semantics. Compare enabled/disabled native captures and preserve the device visual gate for the optical effect.
- Remember that xcbeautify can discard ordinary XCTest `print` output. Prefer published result-bundle attachments; when unavailable, bounded synthetic-image/geometry evidence can travel through a temporary failure message. Never encode real account screens or secrets into traces. Remove temporary diagnostics once the capture is understood and re-run exact-head CI.

## Transparent containers and extended row actions

- Treat SwiftUI material as a visible surface, not as a transparent CSS blur equivalent. When the owner supplies a newer border-only reference, remove the outer material rather than only its added color overlay; preserve the selected segment's separate glass. Compare unselected native pixels to a reference that includes the intended border so legitimate stroke pixels do not fail a fill-transparency assertion. Keep live inventory counts independent of mockup numbers.
- When adding a shared row action, sweep contract tests in every scope, not just the new target's tests. Compilation cannot expose an old assertion that a newly supported accessory must still return nil.
- Keep special-target favourites in the existing store only after proving string-key compatibility. Use canonical target-prefixed IDs, preserve unrelated pin records, render mixed favourites with projection-specific identities, and test the production adapter/repository against a real database for collisions and reloads. An absent load field stays unknown; host weight or an unrelated server model's default zero is not measured load.

## Diagnose consumed touch before tuning drag math

- Trace recognition → activation gates → preview → release in the shipped View. A handle that consumes scrolling but never lifts may have a recognized gesture rejected by application state; passing row-order math or AX activation tests do not exercise that path.
- Do not require hosted SwiftUI `scenePhase == .active` to accept recognized input in a UIKit-owned app. Verify SceneDelegate and UIHostingController environment installation, and record actual hosted phase in native tests before calling that the reproduced device cause. Use framework scene-deactivation events for cancellation where the environment is not the lifecycle owner; do not add an app-wide lifecycle bridge to fix one control.
- Use the authoritative inout state supplied to `Gesture.updating` rather than assuming independently read GestureState is current in another callback. Keep release data independent of its automatic reset: reset hides/cancels preview without persistence, and only successful onEnded saves.
- Exercise production activation with initially nil gesture state, missing initial geometry followed by complete geometry in the same recognition, cancellation, reset/new recognition, and once-only release. Do not latch a session out merely because geometry was unavailable on its first event.
- Use Apple's machine-readable DocC JSON for the updating/reset/onEnded contract when the HTML extraction is a shell. Neither a hosted phase probe nor a direct production-transition fixture is synthetic touch input; report that remaining simulator/device acceptance gate explicitly.

## Identifiers, pixels and geometry

- Give custom stack containers `.accessibilityElement(children: .contain)` before a container identifier so child button identifiers stay discoverable. Recheck after moving fixed chrome outside a `ScrollView`: a new root `VStack` can propagate its identifier over the header.
- Compare rendered glyphs as canonical RGBA pixels, not PNG encodings; keep any channel tolerance to one 8-bit quantization step. Build disclosure fixtures with real toggle actions so the control is enabled.
- Fractional PDF dimensions round to raster pixels at `UIImage.scale`: assert `ceil(points * scale) / scale`, not the source points.
- Normalize `CGFloat`/`Double` before Swift Testing equality; mixed types can report equal-looking values as unequal.
- Continuous location-tree guides draw through the full row height behind the flag column (an expanded parent extends only below its flag); a fixed-height mark leaves gaps under Dynamic Type. Keep full-row selection backgrounds outside content insets.
- A tap-only primitive button style keeps separate native buttons, honours the environment's enabled state for tap and AX activation, and dispatches once per AX activation. AX tests and programmatic scroll offsets don't prove physical drag cancellation.

## UIAlertController unit tests

The in-process AX harness may not activate UIKit's private alert wrapper (`accessibilityActivate()` can return false without a product defect). Assert the constructed alert's title, message, action styles, nil Cancel handler and exact destructive handler wiring instead. UIKit stores the handler as an Objective-C block: if test-only KVC retrieves it, require non-nil and invoke it as `@convention(block) (UIAlertAction) -> Void`, keeping that bridge in the test target. Don't add a production action factory just to test UIKit callbacks, and don't claim this proves physical tap or VoiceOver activation.

## Keep verification honest

- Register the test file only in WindscribeTests and prove its resolved PBX path and exact membership. Before reusing existing test doubles or assertions, verify that their file is actually in the test target: unregistered historical suites can reference retired constructors and are not evidence of the active contract.
- Retain native screenshot attachments and test long text/Dynamic Type separately from AX activation.
- Test the whole sheet against both short and tall proposals. Fixed chrome can exceed a short window at accessibility sizes; retain scrollable/adaptive composition instead of relaxing size assertions.
- Read actual Apple declarations (DocC JSON) before relying on an API shape, then build and run the suite locally with Xcode on a simulator; exact-head MR CI remains the final gate.
- Separate focused native success from unrelated General/receipt timing failures. Do not claim a green full suite from passing feature tests, or rewrite unrelated tests just to clear the gate.

## Authorized async-test stabilization

When the owner explicitly authorizes fixing timing-dependent tests, keep the revision test-only and replace scheduling assumptions with observable synchronization.

- For receipt overlap, gate the mock's first API request, wait until it is actually entered, invoke the duplicate operation while the first remains held, then release and await cleanup. Let unexpected subsequent API entries proceed rather than gating every call: otherwise a deduplication regression can hang the test instead of failing assertions. Assert that the overlap is skipped, only one API request occurred, and a later sequential verification is accepted. Release the gate on failure/cancellation too.
- For stream tests, synchronize snapshot updates, continuation registration/emission and termination in the fixture. Expose subscription readiness and wait for it before emitting. Then await each observable state with a reasonable bounded deadline; Task.yield is not a subscription barrier, and a short wall-clock poll is not reliable under parallel main-actor UI work. Verify cancellation removes the subscription.
- Do not add production actors, queues or delays to compensate for a flawed test. Run the stabilized suites locally (repeat runs help expose remaining timing sensitivity) and still require exact-head CI.
