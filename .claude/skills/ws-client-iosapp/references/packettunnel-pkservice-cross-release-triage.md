# PacketTunnel PKService crash triage across app and OS releases

Use this for `PacketTunnel` `EXC_CRASH / SIGABRT` reports whose triggered thread is parked in `mach_msg2_trap` under `NSExtensionMain` / PlugInKit / libxpc, with no app-owned abort/assertion frame.

## Classify before attributing

Extract for every report:

- app version/build and PacketTunnel binary UUID;
- iOS version;
- process launch-to-crash duration;
- termination signal and triggered thread;
- top crashing-thread frames;
- app-owned work on other threads, recorded only as correlation.

Two reports with the same PacketTunnel UUID, termination, XPC-run-loop stack and subsecond launch timing form a useful signature even when non-crashing workers are at different startup phases.

Read the crash-thread labels literally. `Triggered by Thread: 0` plus `Thread 0 Crashed:` makes every `Thread N:` section without `Crashed` a process snapshot, not a failure stack. Never append an implied `→ SIGABRT` to a worker backtrace or describe its top frame as the crash point. A process-directed `SIGABRT` can leave the selected thread parked in the XPC run loop; without an abort/assertion frame or application-specific reason, the report does not identify the component that requested termination.

Do not infer memory exhaustion from a normal backtrace-bearing `EXC_CRASH / SIGABRT` report. Apple memory-pressure termination is established with a jetsam event report: JSON process/page data, no app thread backtraces, and a reason such as `per-process-limit`. A worker reading a file or initializing Foundation state is not memory proof. Require a matching jetsam report, measured resident memory/file size, or a physical-device reproduction before using “memory exhaustion” as root cause. Treat unbounded whole-file reads as hardening evidence separately.

## Use incidence as a causal discriminator

Cross-tabulate the signature by both app build and OS version, and note the calendar onset.

If the same signature:

- appears on app builds much older than the suspected release;
- begins around a later OS update; and
- is concentrated on a narrow OS range;

then a current app diff is not a credible *introduction*. Reframe the leading hypotheses as:

1. an Apple NetworkExtension/PlugInKit regression; or
2. a longstanding app/extension lifecycle contract newly exposed or enforced by that OS.

A current change can still alter frequency or timing. Separate “root introduction” from “frequency contributor” in the conclusion. If later reports broaden the same signature across much older OS versions, explicitly retract the narrow-OS hypothesis and re-rank build-specific changes from normalized incidence rather than preserving the first story.

Normalize raw report counts by active sessions. Compare `crashes / sessions`, the rate ratio, and the expected crash count in the new exposure at the old rate. Treat a large increase as a prioritization signal, but state the uncertainty: Apple crash counts may include repeated incidents from one device, early TestFlight cohorts can differ, and a simple independent-event interval/p-value is only approximate without unique affected-device and per-OS denominators.

## Compare exact deployed trees

1. Map each build number to its deployed SHA (see `testing-ci-release.md`, "Mapping a build number to a commit"); confirm the pipeline ran `Deploy-iOS-Release` successfully.
2. Compare deployed trees directly. Release branches may diverge; record the ancestry result but use `git diff <old-sha> <new-sha>` rather than assuming a range relationship.
3. Parse `project.pbxproj` at both SHAs for PacketTunnel's exact `PBXSourcesBuildPhase`, frameworks, package products and build configurations. Compare the source arrays directly, then intersect changed paths with actual target members; directory location is not target-membership proof.
4. Compare PacketTunnel Info.plist, entitlements, composition root, and vendored framework tree/blob IDs independently of source membership.
5. Inventory every changed commit/file, then classify it as:
   - compiled into PacketTunnel;
   - bundled native/static dependency;
   - host-app NetworkExtension launch/configuration lifecycle;
   - UI/test/localization or otherwise irrelevant.
6. Reconstruct lazy materialization order rather than treating every target member as launch-time execution. In the legacy Swinject root (still on `main`), first `logger` access constructs the container and runs `injectCore()`; adapter, preferences, API utilities and control-plane objects materialize at different later accesses.
7. Inspect older-build source for the common startup path, not only the suspect release diff.
8. Sweep the direct diff for added `fatalError`, assertion, precondition, abort, force-cast and force-try sites. Absence is useful negative evidence but does not rule out native-dependency or system termination.

For this class of crash, prioritize:

- OpenVPNAdapter/OpenVPN core changes;
- Proxy static archive and Go runtime changes;
- PacketTunnel provider start/stop/completion behavior;
- eager CoreModule/WSNet initialization;
- provider-configuration generation;
- compiler/Xcode changes;
- FileLogger startup work.

## Evidence rules for common candidates

### OpenVPN or Proxy upgrades

A native dependency upgrade is a valid frequency candidate when it runs in the affected protocol path. It cannot explain introduction when the same signature exists on old builds with the old dependency. Require protocol correlation before targeting it:

- UDP/TCP/custom OpenVPN → adapter/core;
- Stealth/Wstunnel → proxy startup plus adapter;
- for proxied paths, compare crash latency with any fixed delayed connect. A crash before that delay narrows attention to extension/core/proxy initialization rather than the later adapter connect.

Inspect exact pinned dependency revisions and source. Repository swaps can hide a major core upgrade behind a small app diff. Compare old/new package URLs, revisions, OpenVPN core, crypto/network libraries, C++ standard, adapter and packet-flow implementation, static/runtime initialization, assertions, socket/run-loop behavior, and the final pin's incremental commits. A complete adapter/core replacement that is lazily constructed and synchronously applied immediately after the first provider log is stronger than nearby UI or logging changes, but still not proven when the triggered thread has no native/app frame.

Treat provider-configuration additions separately from the dependency itself. New custom OpenVPN directives reach synchronous adapter `apply`, but are conditional candidates unless affected reports share the relevant protocol-tweaks setting. A changed statically linked proxy archive can matter before its exported start call through runtime initialization, yet unchanged runtime metadata and a Stealth/Wstunnel-only call path lower confidence.

Inspect every thread for `runtime.raise_trampoline` or `runtime.raiseproc_trampoline` leading into `__kill`. Unlike an arbitrary busy worker, that stack paired with process termination by `SIGABRT` is strong evidence that the linked Go runtime was actively raising a signal, even when Apple marks the extension's main XPC run-loop thread as triggered for the process-directed abort. Confirm which Go archive is actually linked into the affected target, extract its embedded Go version/`GOOS`/`GOARCH` build metadata, and compare archive blob IDs across deployed builds. Keep the scope proportional: one such report promotes the Go runtime/native archive as the leading initiator for that incident, not automatically for every report sharing the broader PKService signature.

### FileLogger

A logger stack on a non-crashing worker is correlation. Trace the exact startup path: `FileLoggerImpl.init` performs directory setup, queues its startup record, starts its timer, and the provider's first `flushImmediately` log runs before required payload validation and adapter application. Timestamp formatting, URL lookup, append, or compaction can therefore be expected beside any subsecond provider failure. Repetition does not turn those worker snapshots into crash frames.

Release-frequency evidence can still promote FileLogger as a mitigation target. Compare exact deployed implementations and mutation semantics rather than saying “the String was too large.” A read/trim/write logger leaves the old bounded file unchanged when the final write fails. An append-before-compaction logger can successfully append and then silently fail during size lookup, full-file parse, or atomic replacement; the oversized file remains, later flushes append again, and constrained extensions can retry retention work against a growing shared file. Independent process queues do not serialize the app-group file. This is a concrete frequency-contributor mechanism even when the XPC-run-loop abort has no logger frame.

When normalized incidence rises materially after append-before-compaction, all supplied reports contain immediate FileLogger work, and OpenVPN/Proxy correlation is absent, prioritize bounded logger hardening over a native dependency rollback. See `filelogger-segmented-storage.md` for the replacement design; for a bounded stabilization patch, reconsider the cap from the real 24-hour support/export need, bound parsing to the newest cap-sized byte tail, compact before appending while reserving incoming bytes, and drop the batch when size lookup, parse, or replacement fails. Prefer this one general invariant for the app and extensions over `isExtension`/PacketTunnel-specific policy when it satisfies the risk. State that this removes correlated unbounded retention work; it does not prove or claim the exact abort cause.

Reject unsupported claims such as a small Swift `String` maximum, a universal extension memory budget, fixed DateFormatter megabyte costs, or “OSLog has zero overhead.” Check the deployed code first: formatter reuse, batch bounds, file cap and the exact compaction trigger can disprove those statements. A size-triggered compaction within a subsecond process lifetime proves only that the path file exceeded/crossed the configured threshold, not how large it was.

### Toolchain

A new Xcode/compiler cannot be the common root when older binaries built with older toolchains show the same signature on the new OS. It may still affect rate and should be tested only if incidence supports that split.

## Audit the longstanding provider contract

Compare old and current `PacketTunnelProvider` for shared behaviors such as:

- `fatalError()` on invalid provider configuration;
- returning without completing `startTunnel` when required payload is missing;
- lazy container/CoreModule/WSNet setup during provider startup;
- asynchronous proxy startup;
- delayed adapter connect;
- start/stop completion ownership and exactly-once behavior.

These are better app-owned candidates than a release-only change when the crash spans old app builds. Do not claim any one caused the abort without matching phase evidence.

## Diagnostic/hardening MR shape

Prefer one bounded provider-lifecycle MR that:

1. replaces fatal/silent validation exits with explicit completion errors;
2. owns the start completion through one synchronized take-and-clear path so startup, stop, and adapter-error callbacks can deliver it at most once;
3. rejects a second start without replacing the original pending handler, invokes callbacks only after releasing the completion lock, and skips delayed proxied-connect work after startup completed or was cancelled;
4. does not simultaneously roll back the logger, OpenVPN or Proxy without candidate-specific evidence.

Local unified-log phase markers are conditional, not a default part of this MR. Before adding them, name the person who will read them and the concrete retrieval workflow. Organizer `.crash` reports do not include unified logs. If no QA reproduction, device-console capture, or user-supplied sysdiagnose collection is planned—especially for a low-incidence crash—those markers are dead diagnostics and must be omitted. If the owner later approves a collection plan, use static privacy-safe phase names at `notice` level; never include endpoints, configs, credentials, account/device identifiers or keys, and never add remote telemetry.

Verification should prove that invalid provider/payload paths complete with errors, no fatal or silent startup exit remains, the handler is cleared before invocation, and competing completions cannot invoke it twice. Build the PacketTunnel-containing schemes locally in Xcode, then require exact-head CI builds plus physical-device cold starts for OpenVPN UDP/TCP, Stealth and Wstunnel, including stop-during-startup with the host foregrounded and backgrounded. Treat a green pipeline as compatibility evidence, not proof that an intermittent system-only signature is eliminated.

## External evidence

File Apple Feedback with representative reports spanning old and current app builds but the same affected OS range. A cross-app-version/new-OS cluster is stronger evidence than one current-build stack. Keep the internal issue open until a later OS/app matrix materially changes the incidence.