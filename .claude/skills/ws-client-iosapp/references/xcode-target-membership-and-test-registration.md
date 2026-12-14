# Xcode target membership and manual test-file registration

When patching PBX blocks programmatically, anchor the object declaration at the start of its line and require the exact `isa` before matching `children` or `files`. An unanchored object-ID match can start at a reference inside another object and insert Swift sources into a resource phase or an unrelated group. Validate executable ownership through `PBXSourcesBuildPhase` specifically, not any target build phase. Resolve each new file reference through its full parent-group path and confirm the intended file exists; a matching basename and parsed project alone do not prove compilation. Compare pre-existing resource phases with the untouched baseline to catch accidental source-as-resource entries.

`Windscribe.xcodeproj` has **no `PBXFileSystemSynchronizedRootGroup` entries** (verify with
`grep -c PBXFileSystemSynchronizedRootGroup Windscribe.xcodeproj/project.pbxproj`, which returned
`0` at the audited head). Folders are therefore *not* auto-synced: a new `.swift` file dropped into
`WindscribeTests/` compiles nowhere and runs never. It will not fail CI — it will silently not
exist. Always register new files in `project.pbxproj` in the same commit.

## Before writing code: prove the symbols you rely on are in the target

A model/extension property that calls into another file only compiles for targets that include
*both* files. Check membership with the repo-root audit script rather than assuming:

```bash
python3 scripts/pbx_audit.py Windscribe.xcodeproj/project.pbxproj \
  --targets Windscribe WindscribeTV WindscribeTests PacketTunnel WireGuardTunnel HomeWidgetExtension \
  --list WindscribeTV
```

Targets differ by branch. `main` also has `SiriIntents`. `neo-5.0` dropped `SiriIntents` and added
`WindscribeUITests`. Read the `PBXNativeTarget` list on the branch you are changing.

**Pitfall — substring false positives.** Do not probe membership with bare filename fragments.
Searching a phase for `'VPNManager.swift in Sources'` also matches `MockVPNManager.swift`, and
`'ConnectivityManager.swift'` matches `MockConnectivityManager.swift`, which fakes an alarming
"production manager is compiled into the test target" result. Either match the full comment
including any prefix, or resolve `PBXBuildFile` → `fileRef` → the `PBXFileReference` `path` and
compare exactly. To list what a target genuinely compiles, extract
`/* (.*?) in Sources */` from that one phase and eyeball the non-`Mock`/non-`Tests` remainder;
for `WindscribeTests` the legitimate non-test members were sample-data/fixture and
test-extension files only.

## Registering one new test file (four edits)

Generate two unused 24-hex-uppercase IDs and confirm they are absent from the file first:

```bash
python3 -c "import secrets;print(secrets.token_hex(12).upper())"
grep -c '<NEW_ID>' Windscribe.xcodeproj/project.pbxproj   # must be 0
```

Then patch, anchoring each edit next to an existing sibling test file (e.g.
`SessionModelCodableTests.swift`) so you land in the right section:

1. **PBXBuildFile** — `<BUILD_ID> /* Foo.swift in Sources */ = {isa = PBXBuildFile; fileRef = <REF_ID> /* Foo.swift */; };`
2. **PBXFileReference** — `<REF_ID> /* Foo.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = Foo.swift; sourceTree = "<group>"; };`
3. **PBXGroup** — add `<REF_ID> /* Foo.swift */,` to the group whose `path` matches the on-disk
   directory (`WindscribeTests/Models` → the `1EA6C2B7…` `Models` group).
4. **PBXSourcesBuildPhase** — add `<BUILD_ID> /* Foo.swift in Sources */,` to the `WindscribeTests`
   sources phase.

Use `patch`, not hand-editing; `project.pbxproj` is ~600 KB and reading it whole floods context.

### Keep `xcodeproj` writes narrow

The Ruby `xcodeproj` gem is useful for discovering groups, targets, real paths, and source-phase membership, but saving an older hand-maintained project may also normalize unrelated comment names or reorder pre-existing objects. Run a save against a scratch copy or inspect the complete pbxproj diff immediately. If unrelated entries move, revert that save and apply only the required object additions with a targeted patch; do not ship serialization noise.

For a new on-disk subgroup, set its actual relative `path`, not only its display `name`. Resolve every ancestor first: existing `Home` and `iOS` groups may be name-only virtual groups under `Features`, so a new Traffic group beneath them needs `path = Home/iOS/Traffic`, not `path = Traffic`. Do not add paths to existing virtual ancestors without auditing their existing children, which may already embed those directory components. A valid object graph and target membership do not prove the compiler can locate the source.

After the minimal patch, use `xcodeproj` read-only as the validator: open the project, resolve each new `PBXFileReference.real_path`, assert the file exists, and assert exactly one matching reference appears in the intended target's `source_build_phase.files_references`. This catches valid-looking group edits that point at the wrong directory or compile nowhere.

## Verify the project file before committing

Run `scripts/pbx_audit.py` on the edited file and on the untouched base, then compare. Expect no new
missing files, duplicate memberships or IDs without object definitions. Some IDs are unresolved at
baseline: `PBXVariantGroup` members (`Localizable.strings`, `LaunchScreen.storyboard`, and on `main`
`SiriOldIntents.intentdefinition`) are not `PBXFileReference` objects. Don't use bare `git stash` (the
stash is shared across worktrees); read the baseline straight from Git:

```bash
git show origin/<base>:Windscribe.xcodeproj/project.pbxproj > "$TMPDIR/baseline.pbxproj"
python3 scripts/pbx_audit.py "$TMPDIR/baseline.pbxproj" --targets <same targets>
```

Your commit must not change the baseline counts.

## Test plan

`WindscribeTests/WindscribeUnitTests.xctestplan` lists only skipped classes
(`ConcurrentDictionaryTest`, `IpRepositoryTests`) plus the target — new test classes are picked up
automatically and need no test-plan edit.

## Build proof

The static checks above are the pre-build gate, not proof. Build every affected scheme locally (`xcodebuild -scheme Windscribe-Debug`, `WindscribeTV-Debug`, plus `xcodebuild test` / `fastlane test` for test files) and confirm a new test actually ran in the results, then rely on exact-head MR CI (`LintCheck`, `UnitTest`, `Build-iOS`, `Build-tvOS`). Run `swiftlint` locally on touched files; `trailing_whitespace` and `line_length` are in `.swiftlint.yml` `disabled_rules`, but stray trailing whitespace is still worth cleaning while touching the line. For scripted PBX edits see the `xcode-project-file-edits` skill (`pbx_audit.py`).
