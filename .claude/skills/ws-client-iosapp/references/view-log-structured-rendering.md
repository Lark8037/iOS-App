# View Logs structured rendering

Use this when changing the iOS **View Logs** screen or writing an issue for its presentation.

## Current source boundary

On both `main` and `neo-5.0` the screen is owned by:

- `Windscribe/Features/Help/ViewLog/ViewLogScreen.swift`
- `Windscribe/Features/Help/ViewLog/ViewLogScreenViewModel.swift`

`ViewLogScreen` renders the complete `logContent` string as one monospaced SwiftUI `Text`, applies one appearance-dependent foreground colour, scrolls to the bottom after loading, supports pinch font sizing, and shares the original string. The view model obtains that string from `LogStoring.getLogData()`.

Reverify live source before acting. A segmented-logger branch may instead expose typed `LogRecord` values (`getLogRecords()`); if the chosen branch already exposes records, don't add another JSON parser.

## Splitting presentation from a logger rollout

If the viewer UI must ship separately from a logger replacement, keep it on the existing `getLogData()` string contract (see § UI-only port below), and don't regress the replacement to a whole-document `drawingGroup` viewer (`filelogger-segmented-storage.md` § Large retained-log export). Remove presentation-only accessors, formatter pieces, mock requirements and tests together. Discover the involved MRs live rather than trusting historical commit IDs.

## Safe presentation contract

For structured field colouring:

1. Treat colouring as presentation-only. Preserve the original log bytes/text, record order, and share/export payload.
2. Style recognized field ranges independently; do not rebuild or normalize the stored log merely to colour it.
3. Keep malformed records, unknown levels, separators, and non-field text visible in the existing appearance-dependent default tone. Rendering malformed input must not crash.
4. Preserve the monospaced presentation, pinch-to-zoom bounds, initial scroll-to-bottom behavior, loading state, and share action unless separately scoped.
5. Reuse named colours already present in the codebase. Inspect `Color+Extension.swift`, `Color+Theme.swift`, and live call sites; do not add raw RGB values or new colour constants when the task explicitly requires palette reuse.
6. Verify both dark and light appearance. “Keep the rest white” means preserve the current default semantic text tone, including its existing light-mode equivalent.
7. Keep visually distinct mappings distinct—for example, a normal blue level token versus a lighter blue message token.

## Readable cell presentation

When the owner explicitly requests replacing coloured JSON with cells, the raw-range-preservation rule above applies to storage/share/export, not to the display layout. Derive presentation entries directly from typed records: compact locale-ordered numeric dates with a two-digit year, retaining milliseconds and the existing timezone; a level/module line and the unescaped multiline message below without a label. Keep monospaced text and the current palette: `unconfirmedYellow`, `seaGreen` debug, `brightBlue` info, `backgroundRed` error, `deepOrange` caller and `learnBlue` message.

Render each timestamp as an ordinary scrolling row, never a pinned section header. Align its leading edge with the cell text (16 points), then leave an 8-point gap before an inline divider after the timestamp. Keep that divider one physical pixel high in white at 0.2 opacity; remove separators between individual logs. Each cell starts with `Info: caller`, `Error: caller`, or `Debug: caller`: capitalize only the display level, attach the colon without a space and colour it with the level, then add one space before the differently coloured caller. Do not change `LogLevel.stringValue` or exported JSON casing to achieve this presentation. Do not restore the removed `Caller` label. Keep the message styling and current fonts unchanged; defer new-UI font changes until the new UI merges to `main`.

Group at displayed millisecond precision, keep groups in first-appearance order and records in source order within each group, and preserve the original ungrouped JSON share order. Keep smaller timestamp text and no implicit minimum list-row height inflating the timestamp. Use a localized `yyMMdd` date template, not uppercase week-year `YY` or month names; test US, UK and Japanese order. Use a virtualized list with one stable identity per record position; duplicate records must not be deduplicated. Format large snapshots off the main actor, retain JSON sharing, and validate non-pinning timestamp scrolling, initial bottom positioning, narrow-width wrapping, pinch sizing, dark/light appearance and large-list scrolling natively. Formatter/view-model unit tests do not prove SwiftUI layout or gestures; check those in the simulator.

## UI-only port onto the JSON-lines API

When the readable-cell UI must land independently on `main`, consume `LogStoring.getLogData()` and keep decoding/level types local to the viewer. Do not import segmented logger models or reconstruct the share payload. Assign the original string directly to the share state; compare UTF-8 bytes in tests, including CRLF, whitespace, escape spelling, duplicate records and unterminated final lines.

Split display input on LF bytes (for example `content.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)`) rather than assuming Swift character/string splitting sees the LF inside a CRLF grapheme. Drop only the final empty component caused by a terminator, not interior blank lines. Decode recognized records for cells; use optional display level/caller/timestamp for raw fallback and omit invented headers. Both logger exports use local `yyyy-MM-dd HH:mm:ss.SSS` without an offset: parse and display in the same timezone, rather than treating the export as UTC. Reject malformed timestamps instead of supplying the current date.

For tests that must survive logger-protocol expansion, subclass the existing `MockLogger`, override only `getLogData()`, and inject it through `LegacyLogStore`; don't add a new direct `LogStoring` conformer that will need segmented-only methods later. Run the formatter/view-model suites locally with `xcodebuild test -only-testing:` on each branch that will carry the UI.

## Issue-writing checklist

A useful visual-improvement issue should record:

- the current single-colour rendering boundary;
- the exact field-to-colour mapping;
- the no-new-colours constraint;
- malformed/unknown-record fallback;
- dark/light readability;
- unchanged content, ordering, zoom, bottom positioning, and sharing.

Do not turn a visual readability request into logger storage, retention, parsing-format, or export-schema work without explicit scope.