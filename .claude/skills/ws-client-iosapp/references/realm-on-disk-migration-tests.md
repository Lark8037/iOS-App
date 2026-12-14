# On-disk Realm migration tests

Verify the exact Realm revision before using fixture APIs. At pinned `befdfa0694a16202d5ea4712361fc8b124e578aa`, `RLMObjectBase.h` exposes `_realmObjectName` and `shouldIncludeInDefaultSchema`; `RealmSwift/Tests/SwiftTestObjects.swift` demonstrates `override class func _realmObjectName() -> String`. This maps a distinct fixture class to the production on-disk table. Exclude fixtures from default schema discovery with `shouldIncludeInDefaultSchema() -> false` and explicitly include them in fixture `objectTypes`.

Give any private/nested fixture an explicit unique `@objc(...)` runtime class name, distinct from the persisted table name returned by `_realmObjectName()`: Realm validates runtime names during class discovery, before default-schema exclusion applies, so a clash can fail unrelated Realm suites too. Test by opening an isolated on-disk Realm with the actual production migration configuration, never by copying its closure or mocking Realm.

Label reconstructed historical schema slices accurately, not as shipped binary fixtures. Derive omitted columns from owned migration history. Explicitly label current-model fixtures stamped with old versions, especially boundary tests that require modern destination columns to exist.

Inspect `LocalDatabaseImpl` before capturing its production migration configuration. If the constructor only stores dependencies and `migrate()` installs `Realm.Configuration.defaultConfiguration`, call it synchronously, capture the configuration and immediately restore the previous default using `defer`. Only then open scratch files with explicit isolated URLs. Never open or clean the app's default Realm or add production seams merely for tests.

Use unique temporary directories and separate throwing autorelease pools for fixture creation, migration open and reopen. Keep accessors within their pool and remove the scratch directory after release. Assert stored versions, primary-key lookup, row counts, preserved values, cumulative preference-copy effects and no repeated side effects on reopen. A populated row is essential: empty tables cannot expose invalid dynamic destination keys.

Keep cumulative migration blocks. Reconstructed pre-addition properties also exercise later copies from the migrated object and detect unsafe missing-property reads from oldObject.

Run these suites locally in Xcode (`xcodebuild test -only-testing:`) and then confirm at exact-head CI; PBX membership checks alone don't prove the tests ran.
