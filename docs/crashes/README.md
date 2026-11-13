# Crash triage

Every week we pull the App Store and TestFlight crash data that Xcode Organizer shows, compare it with [TRACKER.md](TRACKER.md), and open an MR that updates the tracker and [LATEST.md](LATEST.md). The goal is zero crashes, and no crash marked fixed coming back unnoticed.

Team-facing overview: [Crash Triage](https://app.notion.com/p/3ff3486d7afd816c9a80e41cda61bb06) in Notion (Apps → Mobile → iOS).

## Two kinds of crash work

**Zero crash target** (label `zero crash target`). A goal Andre sets for the product: crashes that only show up in Organizer, worked on continuously. They usually can't be reproduced, so they get no QA status or QA label. Each one is a task under [#1142](https://gitlab.int.windscribe.com/ws/client/iosapp/-/work_items/1142), with its evidence in TRACKER.md.

**Reported crashes** (label `Crash`). Found by a user or QA, with a description of what they were doing and usually logs. These come first: they get a normal issue, a test plan and a tested fix. Also find the matching Organizer signature and mark it `fixed` in TRACKER.md once the fix ships, so the weekly report can tell if it comes back.

## Weekly routine

A scheduled agent runs this every Monday by following [WEEKLY.md](WEEKLY.md). The steps below are the same routine for a person doing it by hand.

1. **Refresh Organizer.** Quit and reopen Xcode first: Organizer reuses crash data it already fetched in the same Xcode session. Then `scripts/crashes.py refresh` opens Xcode → Organizer → Crashes and, for iOS then tvOS, shows the last two weeks of each of the last 3 releases in turn, across all builds, products and distributions, then selects every row. Selecting a row is what makes Organizer download that signature's counts and logs; a signature nobody selects keeps its old numbers. It takes about 10 seconds per row, around 10 minutes in all, and Organizer must be left alone while it runs.
   Without Cua Driver, do the same by hand: those filters, then click through the list.
2. **Check freshness.** `scripts/crashes.py status` exits non-zero if the cache is more than 7 days old.
3. **Generate the report.** `scripts/crashes.py report -o docs/crashes/LATEST.md`
4. **Triage "Needs attention".**
   - `untriaged`: add a row to an existing family in TRACKER.md, or start a new family.
   - Only the last 3 releases are covered (`--releases N` changes that). A release is a version with a `release-branch-X.Y.Z` branch (`release-tvos-X.Y.Z` for tvOS) on origin, so TestFlight and dev builds don't count. Crashes seen only on older versions are summed up in one line and otherwise ignored: those users have to update, and a fix in a new release won't reach them.
   - `still crashing after fix in X`: the fix did not hold. Reopen the row (`investigating`) and say what the new logs show.
   - `new in X`: a regression introduced by the latest version. Look at it first.
   - Rows in "quiet or not refreshed" that are `fixed` and have had a full release cycle of sessions can move to `verified`.
5. **Archive the logs.** `scripts/crashes.py archive` uploads the new `.crash` files to the project's package registry as `crash-logs/<ISO week>` and deletes weeks older than 6 months. Archives are listed in the [package registry](https://gitlab.int.windscribe.com/ws/client/iosapp/-/packages?search=crash-logs). Each zip is laid out as `<platform>/<process>/<signature>/<log>.crash` with a `signatures.json` snapshot, so you can cite a log from a tracker row.
6. **Open the MR** with the TRACKER.md and LATEST.md changes. Use the "Needs attention" list as the summary.

When a fix ships, set its rows to `fixed` with the App Store version in *Fixed in*. From then on, any crash in that version or later shows up as *still crashing after fix*.

## Where the data comes from

Organizer caches what it downloads under `~/Library/Developer/Xcode/Products/com.windscribe` (and `com.windscribe (tvOS)`). `scripts/crashes.py` only reads that cache. It never talks to Apple, so nothing is new until Organizer has refreshed. Apple has no public API for App Store crash logs; the App Store Connect API only covers hangs, disk writes and launch diagnostics.

Each signature's counts are relative to the last time Organizer refreshed *that* signature. The report shows the refresh date and leaves signatures with no refresh in the last 14 days out of the active lists.

## Cua Driver for `refresh`

`refresh` clicks through Organizer with [Cua Driver](https://cua.ai/docs/cua-driver), which drives macOS apps through the accessibility API. One-off setup:

```sh
/bin/bash -c "$(curl -fsSL https://cua.ai/driver/install.sh)"
cua-driver permissions grant      # approve Accessibility and Screen Recording for Cua Driver
```

The Organizer controls it relies on are listed at the top of the `refresh` code in `scripts/crashes.py`. After an Xcode update breaks it, look there first.

## GitLab access for `archive`

`archive` uses `glab api`. The GitLab API sits behind Teleport, so `glab` needs a local Teleport proxy:

```sh
tsh login --proxy=teleport.ca3.int.windscribe.com   # Okta sign-in, about 8 hours
tsh apps login gitlab
tsh proxy app gitlab --port 18443                   # leave running
glab auth login --hostname gitlab.int.windscribe.com --api-host localhost:18443 --api-protocol http --git-protocol ssh
```

`tsh` must be v17 or newer. The `glab auth login` step is a one-off; the token needs the `api` scope. If `glab` prints `invalid character '<'`, the proxy is not running or the Teleport session has expired.

To fetch an archive: `glab api projects/ws%2Fclient%2Fiosapp/packages/generic/crash-logs/<week>/crash-logs-<week>.zip > logs.zip`, or open it under Deploy → Package registry in GitLab.
