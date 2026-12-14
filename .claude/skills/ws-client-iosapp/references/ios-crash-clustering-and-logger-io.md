# iOS crash-report clustering and evidence discipline

Use this when Organizer/TestFlight/App Store exports contain several `.crash`/`.ips` reports with incomplete or system-only crashing stacks.

## Cluster from the crashing thread first

For every report, extract:

- app version/build and OS version;
- exception type and termination reason;
- triggered thread;
- top frames on the **crashing** thread;
- app-owned frames on the crashing thread, if any;
- app-owned activity on other threads, recorded separately.

Group reports by exception plus the top crashing-thread function family. Do not group all `SIGTRAP` reports together. A deterministic Swift `Array index is out of range` in app code is a different defect from a `libxpc`/dispatch-mach trap even when the reports came in one export batch.

A busy app-owned stack on a non-crashing thread is correlation, not a root-cause frame. Say that explicitly in the issue/MR. Repetition across several reports can justify removing bounded app-owned risk, but not claiming causality.

For launch-time `DYLD 1 Library missing` reports, read the named missing library and referring image before interpreting the dyld backtrace. A dependency such as CydiaSubstrate referenced by an unexpected injected dylib is a separate installation-provenance bucket, not evidence of an ordinary app/extension source regression. Verify checked-in linkage and, when available, the signed artifact before making a categorical packaging claim. Do not infer who modified the installation.

Reconcile supplied report files with reported Organizer occurrence totals. Count distinct incident IDs programmatically and distinguish representative exports from per-signature occurrence counts. Matching installation-container metadata supports repeated failures from one installation but is not a stable user identity; never report the raw identifier. Keep TestFlight and App Store cohort/session denominators separate and do not turn crashes-per-session into affected-user percentage.

## Interpreting a libxpc invariant trap

`_xpc_connection_release_message.cold.3` with `EXC_BREAKPOINT`, `SIGTRAP`, and ARM `brk 1` is an intentional libxpc invariant trap while dispatch/Mach is handling or releasing an XPC message. It does not identify the owning connection and is not itself a Swift bounds/fatal-error signature.

Plausible sources include an Apple framework/libxpc defect, cancellation/reload/release of an XPC-backed framework object while a message or reply is in flight, or unrelated memory corruption. NetworkExtension is only one possible XPC client; AVRouting and other frameworks can produce the same lower stack. Do not claim the logger or VPN manager caused the trap when the crashing thread has no corresponding Windscribe frame.

A same-build-only export supports a build-specific cluster but does not prove the defect was introduced by that build; compare earlier release counts/signatures before saying “exclusive.” A matching signature across iOS 18 and iOS 26 also disproves an iOS-26-only frame.

## Reconcile release source with current source

1. Identify the exact shipped build, not only current `main`: the build number is the pipeline IID (see `testing-ci-release.md` § Mapping a build number to a commit). Verify that pipeline's successful `Deploy-iOS-Release` job and use its SHA as the shipped source boundary, not the release-branch tip or a marketing-version commit.
2. Resolve the preceding deployed release the same way. For TestFlight/public-testing regressions, inspect successful `Deploy-iOS-Release` jobs immediately preceding the report build; the best baseline can be an earlier build of the same marketing version rather than the previous App Store version. Compare deployed SHAs directly because release branches may have diverged.
3. For narrow candidate paths, compare Git blob IDs at the baseline SHA, report SHA, and current target. Identical blobs prove that source path did not change across those boundaries even when the rebuilt binary UUID changed because of build metadata or unrelated inputs. Inspect package and vendored-binary inputs separately. Do not classify a change as newly shipped merely because its commit/MR appears in a release comparison: diverged/cherry-picked release histories can list work already present in the baseline tree. Verify each claimed behavioral delta at both exact deployed refs. For a whole-release audit, reconcile the diff's path set with recursive blob-tree differences and inspect actual deployment traces for toolchain/build-flag drift.

For extension-crash increases, trace changes to host-side recovery, failure classification and protocol selection even when provider code is identical. Distinguish newly introduced crash mechanisms from extra exposure to an existing startup/teardown defect. Broader failover can increase attempts for formerly terminal errors, while early failure detection can remove an old same-protocol timeout retry; neither implies a universal increase. Compare bounded per-failure attempt sequences and, when available through existing Apple data or owned-device tests, extension launches rather than treating host sessions as tunnel-start counts.
4. Audit both direct and indirect candidates: newly added XPC-backed framework calls/lifecycle changes, dependency changes, and repeated non-crashing-thread work. Reconstruct startup/foreground call order and check whether an apparent serialization guard actually covers all callers or only one path.
5. Read prior crash issues, MRs, final notes, and rejected fixes. Earlier releases may show the same subsystem failing with a different terminal signature. A speculative fix that changed that subsystem immediately before the new cluster is stronger evidence than filename proximity alone.
6. Keep distinct crash families in separate commits/MRs. Do not bundle a deterministic app crash into a hypothesis-driven mitigation for a system-only crash.
7. Check whether a current-target fix already exists but was absent from the shipped release before opening another MR.

## PacketTunnel startup `SIGABRT` without an abort frame

Treat `EXC_CRASH / SIGABRT` cautiously when the triggered thread is the extension main thread blocked in `mach_msg2_trap` beneath `NSExtensionMain`, PlugInKit, and the XPC run loop, with no `abort`, assertion, exception backtrace, or app-owned frame. The signal interrupted the run loop, but the report does not identify who requested the abort. Do not label the logger, OpenVPN, wsnet, or NetworkExtension source as the root cause from that stack alone.

Cluster repeated reports using the extension identifier and exact binary UUID, exception/termination signal, triggered-thread function family and register/offset shape, launch-to-crash interval, OS build, and framework UUIDs before comparing incidental worker activity. Two reports with the same PacketTunnel UUID, the same main-thread XPC/run-loop signature, and sub-second launch termination are one startup-abort family even when one non-crashing worker is formatting a logger timestamp and another is resolving or writing the log URL.

Those worker stacks establish the startup phase only. `FileLoggerImpl` is created during extension core composition and immediately queues a startup record, so seeing it beside a sub-second extension failure is expected and is not causal evidence. Each process has its own serial logger queue while host and extensions may touch the same app-group file; that is a residual concurrency risk, but a non-crashing file worker plus a signal-delivered main-thread abort is insufficient evidence to add cross-process locking or split logs.

Before calling the family a recent release regression, compare its Apple incidence across old app builds and OS minors. If materially different old builds—with different logger, OpenVPN adapter, proxy, and compiler generations—show the same PKService signature only on newer OS minors, the recent diff cannot be the introduction. Reclassify recent native/dependency changes as possible frequency contributors and investigate either an OS regression or a longstanding extension lifecycle contract newly enforced by that OS. Normalize raw counts by active sessions when possible.

Compare the longstanding `startTunnel` surface across those builds: invalid provider configuration, missing payload completion, lazy core/native initialization, proxy startup, delayed connect, stop-during-start, and exactly-once completion delivery. A bounded hardening MR may replace trap/silent-return paths with explicit completion errors and serialize start completion without changing FileLogger, OpenVPN, Proxy, or remote telemetry.

Before adding local `os.Logger` phase markers, name the person who will read them and the concrete retrieval workflow. Organizer `.crash` reports do not include unified logs. If no QA reproduction, device-console capture, or user-supplied sysdiagnose collection is actually planned—especially for a low-incidence crash—those markers are dead diagnostics and should not be added merely because they could theoretically narrow a future report. Prefer Apple incidence comparison, source/lifecycle hardening, and Apple Feedback until the crash frequency justifies an operational collection plan.

If a human groups attachments by upload order but the signatures disagree, follow the signatures and state which filenames form the actual pair. Do not force unlike app and extension crashes into one family.

## Distinguish direct logger exceptions from correlated work

When `Last Exception Backtrace` and the crashing thread both show `NSConcreteFileHandle.writeData:` called by the logger, classify it as a direct logger I/O exception, not the system-only XPC family. Legacy `FileHandle` methods raise Objective-C exceptions Swift can't catch; check whether the shipped sink (legacy or segmented) still uses them, and apply `filelogger-segmented-storage.md` § Throwing FileHandle boundaries. Don't claim the report identifies the filesystem error when no reason/errno is present.

For Realm migration exceptions, resolve the exact shipped line and compare the destination model's persisted properties. Optional chaining on `newObject?["field"]` only handles a missing object, not an invalid property name. A cumulative old-schema migration can still write a removed/renamed property in the current schema; distinguish this setter failure from previous missing-old-schema getter fixes. Confirm the same mismatch remains on the current target before recommending another fix.

When that exiting thread bottoms out in `crosscall2`, the Go runtime terminated the process from inside a C→Go call into `libs/Proxy.xcframework` (`Initialise`/`StartProxy`/`Stop`), which PacketTunnel only makes when the ovpn payload has a `local-proxy` line (Stealth/WStunnel). Go-created threads start at `mstart`, not `crosscall2`. In the wstunnel Go source (behind `Proxy.xcframework`) the candidates are `log.Fatal`/`Logger.Fatal` (`os.Exit`), or an unrecovered panic such as `Stop()` calling the nil `cli.Logger` before the async `Initialise` runs. `Stop()` also sends on the unbuffered `cli.Channel` and can block `stopTunnel` forever if the accept loop is not running. `runtime.raise_trampoline → __kill` is the same Go-terminated family.

For PacketTunnel signal-delivered aborts, inspect every thread for `runtime.exit_trampoline → exit → __cxa_finalize_ranges` and native static destructors. This is evidence of concurrent process teardown, not proof that the destructor on a non-triggered thread caused the abort. Keep different triggered-thread signatures separate provisionally even when teardown could connect them.

## Producer feedback loops can dominate logger evidence

When a crash cluster shows continuous FileLogger work, trace the producer before changing storage. One verified failure shape is:

1. a session refresh failure emits a disconnect-reason check trigger;
2. lifecycle recovery calls `ConfigurationsManager.getGeneralConnectError()`;
3. that path calls `NETunnelProviderManager.loadAllFromPreferences()` and logs an immediate IPC failure;
4. the error is swallowed or does not classify as auth failure;
5. lifecycle immediately calls `keepSessionUpdated()` again with no delay or retry budget.

This can create both an application retry loop and an XPC loop. Repeated `loadAllFromPreferences` calls are a more direct candidate for a host-app `_xpc_connection_release_message.cold.3` trap than a logger worker on another thread. Fix the producer retry loop first; logger memory/storage budgets are covered in `filelogger-segmented-storage.md` § Runaway producers.

Compare exact deployed blobs before calling this a build regression. If the session/lifecycle/configuration-manager and logger blobs are identical across a crash-free and crashing build, the mechanism is latent in both; investigate which runtime condition or connection/start cadence activated it. Crash backtraces showing compaction establish compatibility with the mechanism, not that the repeated log message was present on that device.

## Updating a hypothesis after a mitigation ships

When a later deployed build still contains the same system-only signature after a bounded mitigation:

- verify the mitigation is present in the exact deployed SHA;
- note whether the new report still shows the previously correlated subsystem on any thread;
- say the mitigation did not eliminate the family, not that it failed in every respect;
- reduce confidence in the old correlation when the new report lacks it;
- promote the next already-source-grounded lifecycle candidate rather than inventing a replacement cause.

For the Windscribe `libxpc` release-message family, persistence after the logger mitigation—especially a report with no logger frame—supports continuing the NetworkExtension manager-load lifecycle audit: inventory `loadAllFromPreferences`/save/remove/error queries by lifecycle event and look for an initialization load overlapping a foreground refresh. The narrow candidate is deduplicating one in-flight manager load while preserving fresh-manager behavior; don't revert freshness wholesale. See `vpn-networkextension-policy.md`.

## Privacy-compatible evidence strategy

Windscribe's no-logs boundary applies to crash investigations: do not propose Crashlytics, Sentry, custom backend metrics, automatic breadcrumb uploads, or another service that sends app/VPN activity to a Windscribe or third-party backend. App logs remain local and accessible only to the user, who may choose to share them. A raw `.ips`, sysdiagnose or local log is useful only when a user/tester explicitly supplies it; do not design the investigation around silent field collection.

For a very low-frequency system-only crash, QA logging may be operationally unlikely to catch the event. Prefer this order:

1. ship the smallest app-owned mitigation justified by repeated evidence;
2. compare the signature's incidence using Apple's already-available App Store crash reports in the next build;
3. obtain the matching system binary/dyld cache and disassemble the exact libxpc function/UUID when the private assertion is the missing fact;
4. perform a focused source/lifecycle audit and targeted fix if the signature persists.

Do not install a SIGTRAP/Mach exception handler merely to inspect a private framework failure; it is fragile and can interfere with Apple crash reporting. Apple Feedback with full existing reports is compatible with this strategy. Keep the issue open through release comparison because disappearance after a mitigation supports contribution, not exact causation.

## Bounded app-side mitigation

When repeated reports show the same app-owned work on non-crashing threads beside a system-only crash, remove only the concrete repeated risk and preserve evidence limits. For logger storage, retention and I/O rules use `filelogger-segmented-storage.md`.

## Evidence language

Use language such as:

> The crashing thread has no Windscribe frame, so this does not prove FileLogger caused the trap. It removes repeated full-file parsing and replacement correlated with the growing cluster.

A green candidate pipeline proves compilation/regression compatibility, not elimination of an intermittent system-only signature. Keep the tracking issue open until a later release shows the signature materially reduced or a stronger root cause is found.
