# FileLogger segmented-storage notes

Use this reference when reviewing or changing the iOS/tvOS client's process-owned logger. Live source and `docs/FileLogger.md` remain authoritative; verify the branch because composition and migration state can change.

## Ownership and file lifecycle

- `FileLoggerImpl` is the compatibility facade. It owns one `SegmentedLogWriter` and one `JSONLogExporter`, initialized once; logging calls must not rebuild the component graph.
- Each concurrently running process writes only under its own app-group subdirectory. iOS and tvOS may share the logical `app` identity because they run on separate devices; extensions that coexist with the host need distinct identities.
- A segment is **not one file per record timestamp**. The writer keeps one active file until the current one-hour bucket ends or the file reaches 1 MiB.
- `bucketStart = floor(timestamp / 3600) * 3600`.
- The first flushed record lazily creates `segment-<bucketStart>-<firstRecordOffsetMicros>-<uuid>.wslg`; later records append until time or size rotation.
- Crossing an hour or reaching 1 MiB creates another file. A process restart also creates another file, preventing append after a prior process's partial final record.
- `LogSegmentFileName` creates/parses the filename. `LogSegment` is only metadata (`process`, `bucketStart`, `sequence`, `url`); it owns neither records nor an open handle.
- Physical retention has two independent upper bounds: 24 hours and 10 MiB per process directory. Before creating a segment, the writer removes expired files and then evicts oldest closed files until 1 MiB is reserved inside that budget. Viewing/export can return only the records still available inside both bounds.
- Files contain one versioned `WSLG` header followed by length-prefixed binary frames. JSON exists only at export.
- Keep physical retention explicit: `LogRetention.duration` is currently 24 hours and drives writer cleanup, legacy-archive expiry, and the complete View Debug Logs window. A narrower presentation/submission window is not a retention policy and must never be reused for deletion.
- Model export intent explicitly rather than scattering raw durations through UI code. The verified product contract is 24 hours for viewing and 2 hours for submission; a purpose-aware exporter can map `.viewing` to physical retention and `.submission` to `min(physicalRetention, submissionDuration)`.
- Keep the no-argument compatibility API mapped to viewing. Inventory every actual Send Debug Logs path—including current Help, legacy Help, protocol-connection failure submission, and tvOS—and opt each one into `.submission`. Ordinary share/export surfaces remain viewing unless Product says otherwise.
- Load each process directory once into an oldest-first FIFO at writer initialization. Initialization removes expired files and trims already oversized history to 10 MiB. On rotation, flush the old active batch, remove expired entries, then evict additional oldest closed files until one full active segment is reserved inside the process budget before creating the replacement. Read file sizes through fresh filesystem attributes; cached URL resource values can remain stale after appends on Darwin and silently defeat byte eviction. This avoids historical decoding/compaction while bounding disk growth under a runaway producer.
- A reader/exporter can still discover all process directories independently. If export triggers physical cleanup, return/resume the completed artifact first, then schedule segment/archive deletion on a utility queue so the caller does not wait for deletion-related file access. Compute two cutoffs for submission: the 2-hour output cutoff and the independent 24-hour cleanup cutoff. Keep record-timestamp filtering inside streaming export as a defensive output invariant; it is not a substitute for lifecycle cleanup.
- Deleting by bucket end preserves a file that may still contain a visible cutoff record. Physical storage may conservatively retain one extra hour bucket only while the byte budget has room; export still filters each purpose to its exact cutoff.
- In `DEBUG` iOS app builds only, count accepted records in one-second windows and notify the application boundary after more than 1,000 records. Use a 60-second detector cooldown and suppress duplicate visible alerts. Keep the detector, notification, and UI observer inside `#if DEBUG`; configure it only for the `.app` process so extensions and release builds contain no user-warning path.
- Test the default physical duration and an injected shorter duration together: expired files disappear, records exactly at the cutoff remain, and older records are excluded from viewing. Add a purpose-split test with records at three hours and one hour: viewing includes both, submission includes only the one-hour record, and both physical segment files remain. Add a blocking cleanup-reader test proving artifact delivery does not wait for deletion, and make asynchronous cleanup assertions poll/wait rather than race the background task.

## Runaway producers and storage budgets

Age retention alone is not a resource bound. A feedback loop can generate a full 24-hour volume in seconds, and a bounded pending queue limits memory only when the writer falls behind; it does not limit disk growth when append throughput keeps pace.

- Fix the producer loop first. Logger backpressure is defense in depth, not the application retry policy.
- Give segmented storage an explicit per-process byte budget independent of the 24-hour viewing contract. The resource budget must not silently become the export/presentation cutoff: export every retained record still on disk for the selected time window.
- Enforce the budget before append while reserving the incoming encoded bytes. Rotate a segment that reaches its byte ceiling, then remove the oldest closed segments until the process stays within its total budget. Never delete another process's active segment.
- Define failure semantics explicitly. If size lookup, rotation, or cleanup fails, drop the incoming batch rather than append without a bound; do not recursively log the failure.
- Preserve the bounded pending-slot limit as a separate memory control. Under a blocked sink, excess records are dropped before another queue closure is allocated.
- Regression-test a sustained producer faster than normal application cadence: pending work remains bounded, active segments rotate by bytes, total retained bytes stay within the configured allowance plus one explicitly documented atomic-write margin, and healthy later records remain writable after the storm stops.

## WSNet release-level protection

WSNet callbacks carry their own serialized level and therefore do not naturally pass through `FileLogger.logD`'s `#if DEBUG` gate. Historical and segmented implementations must both protect this path:

- Configure WSNet verbose generation with `debugLog: Env.isDebug`, not `Env.isInternal`. Internal Production/TestFlight builds are still non-`DEBUG` and must not generate latency-debug floods.
- After decoding the callback payload, reject `.debug` at the `FileLogger.logWSNet` boundary in the non-`DEBUG` compile branch. Keep this defense even when the upstream switch is correct; a library regression or unexpected callback must not bypass release policy.
- Prefer one literal guard and one write rather than duplicating both compile branches:

  ```swift
  #if !DEBUG
  guard record.level != .debug else { return }
  #endif
  writer?.log(record)
  ```

  In the legacy JSON callback, place the equivalent guard immediately after successful decoding and before assigning `wsnetLog` to the generic batch entry. Keep malformed input on its `.info` fallback.
- Preserve info/error records and malformed-payload fallback behavior.
- A bounded segmented-writer queue limits memory growth but does not make the debug flood acceptable: unnecessary decoding, queueing, dropped higher-value records, and file I/O remain.
- When the replacement logger is developed in a long-running MR while `main` still ships the shared-file logger, apply equivalent protection in two review surfaces: a focused `main` MR for the shipping logger and a separate update to the replacement MR. Do not make the shipping fix depend on the replacement.

Do not infer external-release behavior from the Xcode scheme alone. Verify the deploy job's exact GitLab ref and effective `xcodebuild` arguments. A branch predicate such as `start_with?("release-")` does not match a namespaced ref such as `iosapp/release-branch-3.14.1`; if the override is absent, an xcconfig default can leave `INTERNAL` enabled. CI evidence such as missing `WS_INTERNAL_FLAG=`, an internal app icon in the archive trace, or `debugLog: Env.isInternal` explains why a Production-scheme build still emitted WSNet debug records.

## Throwing FileHandle boundaries

Use `seekToEnd()`, `seek(toOffset:)`, `read(upToCount:)`, `write(contentsOf:)` and `close()` throughout logger I/O; legacy methods can raise Objective-C exceptions that Swift `do/catch` cannot handle. These APIs are available below this repository's deployment floors. After append failure, close best-effort and rethrow the original error. The segmented writer must discard its active segment and byte counter because an error can leave a partial frame; preserve the file's complete earlier frames and write later records to a fresh segment, without retrying or recursively logging the failed batch.

Keep export input errors separate from output/consumer errors. Best-effort open/seek/read of a source can skip that source, but make the record-consumer closure throwing and propagate flush/write/output-close errors to the export caller. Never wrap the whole reader in `try?`, because that would swallow destination failures. Remove an incomplete export artifact through the existing outer cleanup, and require successful output close before returning it.

Prefer a narrow defaulted file-opening closure over a new I/O abstraction when fault testing requires a particular real Foundation handle. Test a read-only handle for write failure, a pipe for seek failure (keep its peer alive and avoid SIGPIPE), a closed handle, partial-tail recovery in the same hour preserving earlier/later records, and output failures both at final flush and inside segment/legacy consumers. A prefix followed by an induced failure models partial progress; do not claim it reproduces a kernel short write. Run these in the native Xcode test target (Darwin `FileHandle`/`Data` semantics differ from other Foundations).

## Immediate flush semantics

`flushImmediately` is a durability boundary, not a leftover batching option. In the segmented writer it synchronizes onto the writer queue, serializes the record, and appends it before returning. Keep it for tunnel lifecycle and terminal error paths that call a completion handler or can lose the Network Extension process immediately afterward; otherwise those records can remain buffered for the normal timer interval. Do not remove the API until production call sites have an explicit awaited flush contract. Conversely, do not apply immediate flush to high-volume ordinary logs: it defeats batching and turns a burst into many synchronous file writes.

## Lossless legacy migration

Do not delete `<log root>/windscribe.log` when switching to segmented storage: the upgrade may otherwise discard the only user-shareable evidence for the preceding failure.

- During logger initialization, claim the legacy file with a same-directory move/rename to a uniquely named immutable archive such as `legacy-windscribe-<migrationTime>-<uuid>.log`. Same-directory rename avoids a read/re-encode failure window; the UUID handles concurrent process starts.
- If the move fails, leave the source file in place. Destructive cleanup must happen only after a successful claim.
- Do not parse or re-encode the old file on the writer/startup path. New writes start in process-owned `.wslg` segments; the archive is read-only compatibility input.
- Discover archives at export time rather than capturing a fixed list during initialization, because another app-group process may claim the source first.
- Snapshot each archive's byte length, stream and bound legacy-line parsing, then apply the selected output-purpose cutoff: 24 hours for viewing or 2 hours for submission. Continue exporting healthy segments if an archive is malformed or unreadable.
- Encode the migration time in the archive filename. Remove the archive only after the physical 24-hour retention duration from migration; a 2-hour submission must never expire or delete the remaining archive history.
- Cover exact-byte preservation, source-path disappearance after a successful move, exported legacy records, expiry cleanup, and a move-failure/non-destructive path where practical.

This is intentionally an archive bridge, not a second active writer. Never append new logs to the legacy archive.

## Swift `Data` indexing pitfall

Darwin `Data` may preserve a non-zero `startIndex` after `removeFirst`. A decoder that accepts a mutable/reused `Data` buffer must treat integer values as offsets, not absolute indices:

```swift
let moduleStart = data.index(data.startIndex, offsetBy: moduleStartOffset)
let recordEnd = data.index(data.startIndex, offsetBy: consumedBytes)
let module = data.subdata(in: moduleStart..<messageStart)
```

Using `data.subdata(in: 15..<16)` can crash on the second frame even when the first frame decoded successfully. A test that wraps the remainder in `Data(buffer.dropFirst(...))` can accidentally rebase the indices and hide the bug. Instead mutate the same buffer with `removeFirst(consumedBytes)` and decode the next frame from that buffer.

## Large retained-log export and UI presentation

Removing the legacy character cap changes the presentation contract as well as storage. Trace the complete View Debug Log latency before blaming segment I/O:

1. `ViewLogScreenViewModel.loadLog()` starts on the main actor.
2. `FileLoggerImpl.getLogData()` flushes the active writer, awaits utility-queue export, and reads the temporary artifact.
3. The view model assigns the resulting string on the main actor.
4. SwiftUI/UIKit lays out and displays it.

Benchmark the actual codec/exporter with representative record counts and bytes before optimizing file access. A fast linear export does not prove the screen is fast: in the observed case export of a million records took seconds while the screen took over a minute to appear.

The pathological UI pattern was one unbounded SwiftUI `Text` inside a `ScrollView` with `.drawingGroup()`. `drawingGroup` asks SwiftUI to render the whole subtree into an offscreen layer; after the old 120,000-character cap disappeared, multi-megabyte logs had to be laid out/rasterized before any content appeared. Do not reintroduce a display cap merely to hide that cost when product requires every retained record.

For large local logs, use a scrolling `UITextView`/TextKit presentation with `layoutManager.allowsNonContiguousLayout = true` (or another proven incremental text surface), no whole-document `drawingGroup`, and no animated whole-document SwiftUI scroll. Preserve selection, monospaced font resizing, dark/light color, sharing, and latest-record positioning. Keep export and sharing as separate concerns: a future URL-backed share path can avoid another full `String`, but it is not required to fix initial rendering.

Do not assume one `scrollRangeToVisible` call in `updateUIView` reaches the true bottom. At that point SwiftUI may not have assigned final bounds, and non-contiguous TextKit layout can expose only an intermediate content-size estimate; even deferring one main-queue cycle can leave the view merely partway down. For reliable initial latest-record positioning:

1. Use a small `UITextView` subclass with a pending-initial-scroll flag set when new text is installed.
2. Perform the scroll from `layoutSubviews`, after `window`, bounds, and TextKit storage are valid.
3. Select the end, ensure layout for the last character range, and call `scrollRangeToVisible` for that range.
4. Also calculate the bottom content offset from `contentSize.height - bounds.height + adjustedContentInset.bottom` (bounded by `-adjustedContentInset.top`) and set it without animation.
5. Re-run layout on the next main-queue cycle until consecutive passes report a stable bottom offset, then clear the pending flag. This follows TextKit's evolving estimate without permanently pinning the user, so manual upward scrolling still works afterward.

Verify both requirements separately on the affected physical device (ask the device's owner first) with a comparable retained log: first appearance must remain fast, and the initial viewport must be fully at the newest record. Simulator benchmarks cannot validate TextKit/Metal behavior.

## Integrating a shipping fix into a long-running replacement MR

When the requester asks you to refresh a replacement logger MR after a focused `main` change lands, fetch both live heads and merge `main` into the existing source branch by default. Rebase, push or force-push only when the requester asks. GitLab can correctly mark the branches conflicted even when the conceptual protections match. Preserve the replacement implementation and every later source-owned hardening change while incorporating incoming behavior. Do not blindly keep either side for shared composition: prove at the final tip that `debugLog: Env.isDebug`, the non-`DEBUG` WSNet guard, synchronous terminal-record flushing, and regression coverage still exist. Audit cleanly merged dependency wiring too. Compare the prospective index against both heads and verify target-relative scope before committing; for an explicitly authorized rebase, also use `git range-diff` and an exact old-head push lease. Every new head requires fresh exact-head CI.

## Useful regression coverage

- stable little-endian golden bytes and compact `LogLevel` raw values;
- two consecutive frames decoded from the same buffer after `removeFirst`;
- invalid UTF-8/unknown level/non-finite timestamp recovery;
- incomplete final frame ignored without losing earlier records;
- process restart creates a distinct same-hour segment;
- one corrupted segment does not block healthy segments;
- pending-write slots remain bounded while the sink is blocked;
- exported metadata appears exactly once at the end;
- export exceeds the old character cap;
- exact-byte legacy archive creation, recent archive export, and shared-retention archive expiry cleanup;
- default-retention and injected-shorter-retention proof covering physical segment purge plus exact-cutoff viewing filtering;
- purpose-split proof: a three-hour-old record appears in the 24-hour viewing export, is absent from the 2-hour submission export, a one-hour-old record appears in both, and submission does not remove either retained segment;
- a static/caller inventory proving every API-backed Send Debug Logs surface—including tvOS—requests `.submission`, while View Debug Logs keeps the default viewing path;
- valid and non-JSON WSNet callbacks both produce records;
- WSNet `.debug` callbacks are retained in `DEBUG` builds and rejected in non-`DEBUG` builds, while `Env.isDebug` controls upstream verbose generation;
- oldest-first FIFO cleanup removes every expired front entry but retains the cutoff bucket;
- export returns its artifact before a deliberately blocked background cleanup completes.

## Test seams

- For the legacy shared-file logger, keep test conveniences in the test target (a private extension or convenience initializer over the existing internal seam); don't add a production initializer just to redirect `logDirectory`.
- For the segmented replacement, the injected base directory, `LogProcess`, and `now: @Sendable () -> TimeInterval` are real composition boundaries, so a defaulted internal initializer is fine and also serves tests.
- Export order: stream a timestamp merge across all segments (one cursor per segment, ties keep segment listing order), so View Debug Log and submission read as one timeline. The product requirement came 2026-10-28: process-first blocks made QA misread tvOS logs (tunnel test far from its connect, earlier WireGuard extension starts after a later UDP connect). Legacy archives are emitted first; metadata last.
- One `FileLogger` per process: tvOS once ran `injectCore(process: .app)` twice (Network + TVViewControllers), creating two app writers and two interleaved app segments. Check for duplicate `injectCore` calls when app logs look split.

## CI diagnosis pattern

If Xcode's formatter lists many logger tests as failed but shows no assertion details, inspect suite timing and retries. A test process that repeatedly restarts after the same setup path usually indicates a runtime trap rather than independent assertion failures. Find the common operation (for example, decoding the second record) and compare Darwin-specific collection/index semantics. Reproduce locally with `xcodebuild test -only-testing:` first; keep exact-head `UnitTest`, `Build-iOS`, `Build-tvOS`, and lint as the authoritative final check.

## Review checklist

- Components are initialized once, not per log call.
- Lower-level writer/exporter clocks are injected; the facade owns the production default.
- Non-JSON WSNet input still becomes an info record with module `wsnet`; decoded `.debug` records cannot enter non-`DEBUG` storage, and upstream WSNet verbose generation uses `Env.isDebug`.
- Segment cleanup uses the initialized oldest-first FIFO for both age expiry and byte-budget eviction; size rotation flushes the old pending batch, evicts closed history to reserve one full segment, and then creates the replacement. Verify fresh filesystem sizes drive eviction and successful rotation keeps each process directory within 10 MiB. Post-export deletion remains scheduled only after the artifact is delivered.
- The `DEBUG` burst detector warns once after record 1,001 in a one-second window, cools down before warning again, is configured only for the iOS `.app` process, and is compile-time absent from non-`DEBUG` builds.
- Physical cleanup always uses the 24-hour retention cutoff. Viewing exports 24 hours; every Send Debug Logs path explicitly requests the 2-hour submission purpose, including tvOS and connection-failure submission.
- Record framing constants explain their byte layout.
- Source ordering and `// MARK: -` follow the `windscribe-neo-architecture` skill.
- Documentation explains hourly bucket reuse, restart behavior, filename fields, retention, and lossless legacy archival/export cleanup.
