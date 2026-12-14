---
name: xcode-project-file-edits
description: Use when editing Xcode pbxproj files without Xcode.
---

# Editing Xcode project.pbxproj without Xcode

For projects without `PBXFileSystemSynchronizedRootGroup`, target membership is manual: a file on disk compiles nowhere until the pbxproj lists it, and a deleted file left in the pbxproj breaks the build. Repo-specific notes (targets, CI gates) belong in the repo skill; this is the editing procedure.

## Procedure

1. **Baseline.** Record the untouched pbxproj's per-target Sources/Resources lists and orphan-ID count (repo-root `scripts/pbx_audit.py <pbxproj> --targets A B`). Compare against it later; a few pre-existing orphan IDs are normal.
2. **Plan file moves before deletes.** For a bulk UI deletion, collect every type defined in the files being removed and grep all *surviving* sources of every target for them. Check which targets compile each doomed file: a file in the doomed folder may also be compiled by another target. `git mv` those survivors to their new home first.
3. **Edit with targeted text patches, not a serializer.** Ruby `xcodeproj` and Python `pbxproj` `save()` reserialize hundreds of unrelated lines. Use them only to *load-validate*.
   - Add a file: one `PBXFileReference`, one `PBXBuildFile` per target, the group child entry, and the target's `PBXSourcesBuildPhase` entry. New groups need a real `path`.
   - Delete a tree: resolve every `PBXFileReference`/`PBXGroup`/`PBXVariantGroup` to its full path through the parent-group chain; mark refs under the deleted prefixes, variant groups whose children are all marked, and `PBXBuildFile`s whose `fileRef` is marked. Never delete a group that still has a surviving child: move the child to its new group, then delete the emptied groups. Remove the object lines/blocks and every child-list/phase entry pointing at them.
   - Remove build settings and package product/reference objects that only the deleted code used (e.g. `INFOPLIST_KEY_UIMainStoryboardFile`), after confirming no other target links them. Leave `Package.resolved` alone unless asked; Xcode prunes it.
4. **Validate** with `scripts/pbx_audit.py`: every Sources/Resources entry for every target resolves to an existing file; no duplicate membership; no new IDs without object definitions; group tree has no dangling paths; then `pbxproj`/`xcodeproj` loads the file.
5. **Build proof**: build every affected scheme locally with Xcode or `xcodebuild` (each target whose membership changed, e.g. iOS and tvOS), then confirm the exact-head CI pipeline. Report both in the MR.

## Pitfalls

- **Object IDs are not always 24 hex.** Hand-added objects can use 16–23 character IDs. A regex hard-coded to `{24}` silently skips them, so an audit misses real members and a prune leaves dangling build-file entries. Use `[0-9A-F]{16,24}`.
- **Parse objects line-anchored.** Match single-line `= {isa ...};` objects and multi-line blocks `^\t\t<ID>( /* name */)? = {\n ... \n\t\t};` separately. An unanchored lazy multi-line regex swallows following one-line objects into the previous block and mis-resolves paths.
- **Resolve paths, don't match basenames.** `Foo.swift in Sources` also matches `MockFoo.swift`. Go `PBXBuildFile → fileRef → path chain`.
- **Check for a pre-existing ref with the same name before adding one.** Otherwise the target can end up with two build files for the same basename, and one of them resolves to a non-existent path.

## Audit script

- `scripts/pbx_audit.py` (repo root; reaches `neo-5.0` with the next forward merge): parses objects, resolves paths, and lists per-target phase files, missing files, duplicates and orphan IDs. Run it from the repo root: it resolves file paths relative to the working directory.
