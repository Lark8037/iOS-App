# Project Neo continuous SwiftUI animation planning

Use this reference when a Neo screen needs a continuously animated decorative field, particles, connection-phase morphing, animated primary controls, or a SwiftUI-vs-Metal implementation decision.

## Inspect the supplied wave source before approximating

Locate the supplied HTML and follow its actual Mobile iframe before asking for replacement JavaScript. Ask the design owner for the current prototype export if it isn't local. Its Mobile wave loads `ps3xmbwave/embed.html?v=9`, then `spline-settings.js`, `spline-reverse.js`, `spline.js`, and particle scripts. Inspect both host `wavePayload` overrides and the shader/displacement pipeline: disconnected `rePipelineBlend=0` excludes the large `bandAmplitude` term in the reverse pipeline, so applying that amplitude directly to full-screen sine strokes is not equivalent. Preserve Mobile iframe scaling/cropping when comparing geometry. Numeric setting snapshots and CI do not prove visual fidelity; distinguish source inspection from actual rendered-frame verification.

## Clarify before editing the plan

If Design supplied an interactive prototype but did not specify implementation fidelity, ask before changing the plan:

1. Should the spec target a native SwiftUI approximation, a near-exact Metal port, or document both and recommend after trade-off review?
2. Are prototype constants binding, directional only, or exact defaults that remain tunable?

Do not silently choose a rendering stack or freeze prototype timing. Once answered, propagate the decision through the component tree, PR sequence, verification, and cutover gates—not just a design-note paragraph.

## Inspect repository precedent first

Before recommending an animation API, search current `Windscribe/Features/**` and `Windscribe/Renderer/**` for `TimelineView`, `Canvas`, `MTKView` and `.metal` resources. On `neo-5.0` (2026-12-02) the Home backgrounds already have Metal renderers, for example `Renderer/Wave/WaveMetalView.swift` and `Renderer/Shared/OceanSunsetMetalView.swift`. Plan: `docs/neo/plans/M8-home-background-themes.md`; renderer sharing: ND-018. Reuse those before adding another stack.

## Architecture contract

- Reuse the existing semantic `ConnectionPhase`; do not create a parallel animation-state enum.
- A narrow component VM exposes only semantic phase. It does not expose frame time, interpolation progress, speed, ribbon count, or particle state.
- `HomeView` stays layout-only and places the Home background (`HomeScreenBackground` → `WaveView`) behind content.
- The wave is decorative: no traffic counters, protocol details, IP state, or connection commands.
- `VPNConnecting` is the only state-machine source. Prototype timers never advance VPN state.
- Keep one public component boundary. Do not add a generic renderer protocol before a measured need; private Canvas internals can later be replaced by Metal.

## Defaults extracted from the interactive prototype

Treat these as centralized, tunable iOS View defaults when the owner requests exact-default behavior:

| Phase | Gradient start → end RGB | Blend | Amplitude | Height | Brightness | Particle opacity / base size | Wave speed |
|---|---|---:|---:|---:|---:|---|---:|
| Disconnected/error | `(7,8,13)` → `(37,46,67)` | `0` | `0.20` | `0.50` | `0.98` | `0` / `2.6` | `1×` |
| Connecting | same compact gradient/spline | `0` | `0.20` | `0.50` | `0.98` | `1` / `3.4` | `1.7×` |
| Connected | `(1,7,17)` → `(0,46,96)` | `0.8` | `0.26` | `0.58` | `1.04` | `1` / `3.4` | `3×` |

Other extracted defaults:

- target tween: `900 ms` ease-in-out;
- base spline flow speed: `0.18`;
- particle flow speed: `0.18`, independent of the spline speed multiplier;
- particle count: `2,000`;
- particle size variation: `1.5`;
- idle Connect glow: `2.2 s` loop;
- Connecting pulse: `1 s`;
- stripe travel: `0.7 s`;
- stripe opacity cycle: `2.8 s`;
- Main feature-panel transition: `0.35 s` directional slide+fade; Reduce Motion uses a short cross-fade.

The desktop prototype's telemetry insertion/removal timings (`0.4 s` / `0.3 s`) are historical evidence only.

Canvas ribbon count is not a WebGL constant. A value such as 14 is only an initial approximation and must be called out as tunable.

## Recommended Canvas shape

Use `TimelineView(.animation(paused:))` to supply time and compute an immutable `WaveFrame` before entering the `Canvas` drawing closure.

The local motion helper should:

- retain `current`, `from`, and `target` style values;
- interpolate from the currently rendered value when a phase changes;
- integrate spline travel from `baseFlowSpeed × speedMultiplier × dt`;
- integrate particle time independently from `particleFlowSpeed × dt`;
- clamp `dt` (for example, to `0.1`) after backgrounding;
- preserve horizontal phase while speed changes so crests never jump.

Never mutate motion state from an asynchronously rendered Canvas closure. Compute the frame first, then let pure drawing helpers render background, lower fill, ribbons, and particles.

For the connected morph, retain a stable maximum ribbon set. Disconnected renders one primary band while secondary ribbon opacities are zero; connected interpolates those same layers to their offsets, widths, and opacities. Do not insert/remove ribbon Views during the transition.

Generate ribbon and particle seeds once from a fixed seed. Do not call random generation per frame or body recomputation. Determinism prevents particle teleportation and enables fixed-time snapshots.

## Reviewing a supplied Swift/Metal wave archive

Treat a generated ZIP as an unbuilt proposal, not a replacement for the integrated renderer. Safely inspect/extract it outside the checkout, then compare it with the exact live MR and original Mobile iframe. Check the Mobile scale/crop separately from mesh math; a full-screen copy of the iframe shader does not preserve the phone composition. Convert WebGL clip depth (`-w…w`) to Metal (`0…w`) and account for the opposite window-Y derivative when calculating Fresnel normals. Preserve the existing semantic phases, Reduce Motion, activity pause and gradient fallback rather than importing a demo timer/state machine.

Build the archive's Swift locally with Xcode in a scratch target before judging it. For nested patch payloads, `.connectedPatch` resolves on the contextual `AnimatedPatch` type, not its enclosing settings type; use the declared owner such as `SplineSettings.connectedPatch`. Run displacement fixtures independently through the original JavaScript and supplied Swift, preserving kernel call order; distinguish tiny Float-setting rounding differences from renderer fidelity. Report these as math/compile evidence, not visual validation. Inspect shared texture reuse across in-flight command buffers separately from CPU math correctness.

## Reviewing multi-theme animation archives

Compare each engine with its actual iframe source and the supplied screenshots; a README's claim of a faithful port is not evidence. Cyberpunk terrain needs displaced geometry or an approved equivalent, not just a flat perspective grid. When the CPU already integrates `dt * speed` into travel, do not multiply travel by current speed again in the shader: that changes steady-state speed and repositions the accumulated scene during transitions.

For Canvas2D-to-SwiftUI Matrix ports, inspect framebuffer persistence. A translucent black fill preserves and fades previous glyphs; a fresh SwiftUI Canvas drawing only current tails is not visually equivalent even with identical intensity values. Separate sparse startup caused by above-screen seeds from incorrect steady-state density. Use deterministic seeds and explicit history or a time-derived equivalent for reproducible comparisons. Normalize the source's 0.84 retention to a fixed elapsed-time cadence, independently of a 30 Hz presentation cap; test identical glyph mutation/history at 30/60/120 Hz. Bounded per-cell, per-glyph light history can reproduce accumulation and decay without a persistent UIKit bitmap, but additive native text/font-mask compositing remains a visual approximation requiring device comparison. Test retained old glyphs, steady-state density, analytic wash recurrence, duplicate dates and speed changes, not just current column positions. When a shared timeline supplies active-elapsed virtual Dates, use only those Dates for motion and target changes; mixing Date.now into the clock rebases animation incorrectly.

Trace Sunset's actual shader, CSS opacity and blend state together. A host field named `clouds` may control drift rather than visibility; verify the receiver instead of assuming disconnected means no clouds. Profile static states too: a zero drift value does not stop a continuously drawing MTKView from repeating a full raymarch. Preserve the intended alpha/compositing convention rather than moving CSS opacity into fragment alpha without a rendered comparison.

Prefer adapting the new theme engines behind the existing Home background boundary. Check the live WavePalette before treating Deep Space as a missing renderer, and never replace the integrated wave with an archive copy that drops hardware-compatible sampling, depth/derivative conversion, lifecycle gates or transparent failure handling. Keep screenshot styling judgments separate from native frame-rate, energy and fidelity proof.

For the multi-theme review surface, use the real Look & Feel > Theme dropdown rather than adding standalone previews or DEBUG launch switches. Expose all six choices, default missing/unknown stored values to Windscribe Blue, preserve stable raw identifiers separately from `TextsAsset` labels, and use the existing Preferences reader/writer adapters. Home must seed synchronously and observe theme changes independently of connection phase, with no connection commands. Keep Blue and Deep Space phase mappings beside the other four in `ConnectionPhase+BackgroundTargets.swift`; share the existing wave identity so palette swaps preserve clocks/seeds. Test the real settings action through persisted preferences into an already observing Home model, plus cold recreation, rather than testing only an enum or a preview harness. Preserve unrelated project previews.

## Reusable renderer ownership and palettes

Group reusable animation code physically and in Xcode under `Windscribe/Renderer/<Animation>/`, with a sibling family group only when that animation exists. For the wave, use `Renderer/Wave` and screen-independent names (`WaveView`, `WaveRenderer`, `WaveMetalView`, `ParticleRenderer`, `Wave.metal`), including corresponding test/fixture names. Keep `ConnectionPhase`/`VPNConnecting` out of the renderer tree: the single `HomeScreenBackground` entry owns its injected view model and maps semantic phase to a visual `WaveTarget`; the reusable view owns drawing, clocks, activity pause and Reduce Motion. Remove pass-through screen artwork wrappers instead of retaining parallel background entry points. Do not expand this cleanup into the separate whole-feature Main-to-Home rename.

Keep palette data separate from animation parameters. Preserve current blue defaults—including intentional per-phase differences—and expose the HTML's Deep Space gradients plus a matching edge glow through `WavePalette`. Carry colours through the Metal uniforms, SwiftUI fallback and interpolated edge glow; colour-only changes must preserve seeds, spline/particle clocks and geometry. Cache displacement by its actual inputs (travel, pipeline blend, band amplitude), not the full frame containing colours, or a palette swap at a fixed time can advance temporal kernel smoothing. No app-wide theme manager, persistence or selector UI is implied by accepting palette inputs.

Keep original-JavaScript/GLSL fixture generators clearly documented as offline developer tools. Python/OpenGL is not an app or native-test runtime dependency; the generators provide an independent oracle and reproducible expected arrays. A reviewer asking why they exist is not an instruction to silently delete that provenance. On renderer moves, resolve each PBX file through its parent group paths and verify both physical path and executable/test target membership; also regenerate renamed fixtures to prove their data is unchanged.

## Mobile particle fidelity

Read `particles.js`, `embed.html` and the Mobile iframe's CSS together before porting the shader. The particle ratio comes from the 1920×1080 source canvas, not the cropped phone's aspect. Point sizes are framebuffer pixels at the embed's capped DPR (1.5 on Retina), then scaled by the iframe's 0.8 CSS transform; treating them as native points makes particles too large. Use the existing independent `WaveFrame.particleTime` directly when it already integrates 0.18 flow speed—multiplying again slows particles incorrectly. Preserve deterministic seed construction with the original `[random(), random(), pow(random(), 8) + 0.1]` distribution rather than carrying over an approximation's unrelated drift/color fields.

For sprite geometry under the Mobile crop, instanced quads preserve partial sprites at crop edges and anisotropic resizing; keep the original radial falloff, flicker and additive RGB blending. Distinguish continuous sprite geometry from browser-specific point-size quantization, antialiasing and CSS resampling. Generate regression fixtures by executing the original GLSL with only the geometry adapter, not by translating the new Metal implementation back into another language. Compare per-tile particle intensity normalized by total particle signal so the mostly empty frame cannot dilute an absent-particles failure. Test hidden phases, equal particle timing across connecting/connected, repeated Reduce Motion frames, transition opacity and non-square resizing. Verify seeds through compiled production Swift and register renderer/tests/fixtures in their explicit PBX targets. Native CI and physical-device composition/energy checks remain separate gates.

## Device-only black Metal backgrounds

Acceptance requires the wave and particles to animate across every device supported by the iOS 18+ project. Treat the gradient-only fallback as failure containment, never as successful device compatibility. Preserve intentional Reduce Motion and inactive/off-screen pausing. An OS deployment floor does not imply uniform GPU feature support; audit resource formats and shader operations against the oldest supported hardware, and keep physical-device verification separate from simulator CI.

Check texture-format capabilities before treating simulator rendering as device coverage. Apple's Metal feature tables (R32Float row, note 6) exclude hardware filtering on Apple8 iPhone GPUs such as A15; some Apple7/8 iPad/macOS GPUs do support it, and `MTLDevice.supports32BitFloatFiltering` is the runtime discriminator. A simulator can therefore pass all reference tests while the same `.r32Float` + linear sampler is invalid on iPhone. Preserve float32 data with explicit four-texel bilinear reads (`access::read`) and clamp each integer neighbour after deriving the fractional coordinate from `uv * size - 0.5`; do not silently switch to half precision merely to obtain filtering. Hardware sampling can quantize sub-texel weights, so mathematical interpolation need not be bit-identical; compare ideal interpolation numerically and retain native image-reference tolerances.

An opaque MTKView can cover the independent SwiftUI fallback gradient even when its renderer was constructed successfully but later encoding or GPU execution fails. Keep the view/background/clear transparent before successful rendering, handle both a nil encoded command and command-buffer error completion, and disable the failed surface on the main actor to expose the fallback. Register completion handlers before committing, capture the view/coordinator weakly and avoid waiting for the GPU on the UI thread. Test the actual hosted surface's transparency/failure teardown separately from native wave/particle pixels. Keep the affected physical-device retest open: neither a capability-table diagnosis nor simulator tests verify recovery on the reporter's phone.

For native tests that inspect a SwiftUI `UIViewRepresentable`, mount the `UIHostingController` in a temporary non-key `UIWindow` and await the root's `onAppear` expectation before searching its UIKit hierarchy. Merely calling `loadViewIfNeeded` and `layoutIfNeeded` off-window may leave the representable unmaterialized. Retain the real view assertions, avoid blind sleeps or retrying the assertion, and hide/detach the temporary window in `defer` so the fixture does not interfere with the app/test host. `accessibilityReduceMotion` is read-only: do not set it through `.environment` in previews/tests. A renderer's explicit static option may disable motion, but combine it with the system flag so it can never override an enabled Reduce Motion preference.

Calibrate test-only pixel readers with an asymmetric top/bottom pattern before using view-coordinate crops. Copying `ImageRenderer.cgImage` into a bitmap context does not require an additional vertical flip; an unnecessary transform can move correct native geometry outside the asserted row. If CI prints a failed buffer, reconstruct it only after verifying dimensions, complete byte count and channel layout, and keep orientation correction distinct from a new render. Give pixel wrappers a bounded `CustomTestStringConvertible` description so Swift Testing does not serialize entire image buffers during failures; do not assume concurrent timeout failures are fixed until the full suite reruns.

## Metal renderer

Before committing a `.metal` source, verify the selected Xcode runner has Apple's separately installed Metal Toolchain. `cannot execute tool 'metal' due to missing Metal Toolchain` blocks compilation before native tests; the runner prerequisite is `xcodebuild -downloadComponent MetalToolchain`. Do not call Swift-only math checks or reference GLSL renders native iOS validation. Request runner provisioning rather than hiding this missing dependency with unrelated CI changes.

Validate a source-derived port against independently executed JavaScript displacement fixtures and offscreen original-GLSL images, not self-generated Swift snapshots. The Mobile wave uses a 100×100 mesh, 256×64 float displacement texture, derivative-based Fresnel alpha and a scaled/cropped viewport. WebGL and Metal window Y derivatives have opposite signs; account for that when porting the fragment normal. Keep native offscreen texture comparisons in the Apple test target and distinguish them from real-device performance/visual approval.

The Metal implementation stays behind the reusable `WaveView` boundary and uses a private `UIViewRepresentable` wrapping `MTKView`. The renderer owns command queue, ribbon and particle pipelines, uniforms, interpolation, and frame timing. SwiftUI passes only phase, Reduce Motion, and scene activity.

Important details:

- `updateUIView` may run for unrelated SwiftUI updates; repeated identical targets must no-op or the 900 ms tween restarts continuously.
- Guard render-pass descriptor, drawable, command buffer, and encoder; do not force-unwrap drawables.
- Pause the view when inactive and draw one static frame under Reduce Motion.
- Port spline/particle math to Metal Shading Language; do not embed JavaScript/WebGL.
- Add `.metal` files and any renderer sources to explicit Xcode target membership. The repo does not use filesystem-synchronized groups.
- iOS and tvOS target membership/behavior require separate verification.

## Other Main-screen motion

### Connection button

Derive presentation from `ConnectionPhase` and keep a local `phaseStartedAt`:

- disconnected/error: `Connect`, 2.2-second glow loop;
- connecting: `Connecting…`, disabled, 1-second pulse + 0.7-second stripe travel + 2.8-second stripe opacity;
- connected: static `Disconnect`;
- disconnecting: disabled `Disconnecting…`; do not imitate a prototype that returns to Connect before the real phase changes;
- Reduce Motion: labels/fills remain, continuous loops and stripes stop.

### Liquid Glass over continuous animation

The real iOS disconnected frame owns the shinier surface treatment for every state; Android connecting/connected frames supply composition only. The repo's iOS 18 floor requires two paths:

- iOS 26+: native `glassEffect(_:in:)`, `.buttonStyle(.glass)` / `.glassProminent`, `Glass.interactive(_:)`, and `GlassEffectContainer`.
- iOS 18–25: one shared material/gradient/border fallback in the View layer.

Apply appearance modifiers before `glassEffect`. Do not place manual blur/material under native glass. Use `GlassEffectContainer` only for related controls, not the entire wave/screen. Keep connecting stripes/pulse as state overlays while glass owns material/highlight/pressed response. Profile and snapshot the final glass controls composited above the wave; a wave-only benchmark is incomplete.

## Accessibility, lifecycle, and proof

- Pause continuous rendering when off-screen or `scenePhase != .active`.
- Mark decorative animation `allowsHitTesting(false)` and `accessibilityHidden(true)`.
- Reduce Motion uses static but state-distinct frames: compact disconnected/error, compact connecting with fixed particles, and braided connected.
- Unit-test phase→target mapping, interpolation boundaries/midpoint, phase continuity on speed changes, resumed-`dt` clamp, deterministic seeds, and identical-target no-op.
- Snapshot fixed timestamps for every phase and every Reduce Motion equivalent.
- Profile physical-device frame time, dropped frames, CPU/GPU use, and energy impact with the final Liquid Glass/fallback controls composited above the wave. A 60 Hz target means a 16.7 ms frame budget.
- If exact defaults miss the gate, escalate to Metal rather than silently weakening Design values.

## Pitfalls

- Do not drive continuous animation by repeatedly writing `@State` from a `Timer`.
- Do not calculate travel as absolute time × current speed; speed changes cause phase jumps. Integrate distance over `dt`.
- Do not tie particle time to the spline speed multiplier when the source prototype advances particles independently.
- Do not randomize every frame.
- Do not let mock connection delays, telemetry cadence, or graph windows become product contracts; if later mobile frames remove telemetry, delete its active provider/animation/layout scope entirely.
- Do not copy flat Android surfaces into iOS when a real iOS frame owns glass styling for all states.
- Do not benchmark the wave without the final glass/fallback composition above it.
