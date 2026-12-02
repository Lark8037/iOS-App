# Storage, GRDB, Realm migration, and locations

Current source is transitional: GRDB is primary for migrated data while Realm/migrator may remain for upgrade compatibility. Do not remove Realm because the latest install path no longer reads it; follow the branch-current detailed decision and migration state. At the audited point the detailed Neo decision required a post-Neo three-month forced-upgrade soak and overrode shorter roadmap wording. Sessions/credentials belong in Keychain paths, not general database rows.

## Real Realm migration regression fixtures

See `realm-on-disk-migration-tests.md` (isolated on-disk Realm with the production migration configuration; no mocked Realm).

## Fresh reinstall auth state

A reinstall resets `UserDefaults` but can leave Keychain auth cached in `UserSessionRepository`; see `session-install-migration-startup.md`.

## Location ordering

Location/geography ordering can be lost when cache/DAO queries omit stable ordering. At the last check (main and neo-5.0), deterministic ordering lived in `LocationListRepositoryImpl` (`Repository/Locations and Servers/LocationListRepository.swift`) (`sortOrder`, then `name`, then `id`, including cached reads); `GRDBLocalDatabaseImpl.getLocations()` itself remained unordered. Preserve the repository-boundary invariant across API import/cache/UI rather than claiming GRDB performs the ordering. Verify migration from shipped versions and fallback/digest behavior, not only fresh installs.
