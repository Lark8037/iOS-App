# Weekly crash triage: agent instructions

Instructions for the agent that runs the weekly pass unattended. The scheduler's prompt only says to follow this file, so the routine changes here, in review, rather than in someone's automation settings. A person doing the pass by hand follows [README.md](README.md) instead.

Nobody watches the run. Finish every run with a desktop notification (step 8), including when you stop early.

## 1. Branch

- Fetch `origin`. Base the work on `origin/main`.
- Create `crash-triage/<ISO week>`, e.g. `crash-triage/2026-W43`. If that branch already exists on `origin`, an earlier run this week got as far as pushing: stop and notify.

Touch only `docs/crashes/`. Never change app code, close issues or merge anything.

## 2. GitLab access

`glab` reaches GitLab through a local Teleport proxy on port 18443 (see README.md).

- `tsh status`. If it says not logged in, or the certificate has expired, don't try to log in yourself: Okta needs the user at the keyboard. Remember that GitLab is unavailable, carry on with steps 3–5, skip 6–7, and put these exact commands in the notification so the user can paste them:
  ```
  tsh login --proxy=teleport.ca3.int.windscribe.com
  tsh apps login gitlab
  ```
- If logged in and nothing is listening on 18443, start `tsh proxy app gitlab --port 18443` in the background.
- Check with `glab api user`. HTML instead of JSON, or `invalid character '<'`, means the proxy is not up.

## 3. Refresh Organizer

First quit and reopen Xcode (`osascript -e 'tell application "Xcode" to quit'`, wait for it to exit, then `open -a Xcode`). Organizer serves crash data it already fetched in the same Xcode session, so a long-running Xcode hands back last week's numbers. Then run `python3 scripts/crashes.py refresh`. It takes 10–15 minutes and prints one line per crash point, then a summary line.

Check that every release ended with either `selected N crash points` or `no crashes in the last two weeks`, and that the run exited 0. It exits 1 when a release couldn't be selected (`not covered, run again`) or when most points came back from cache (`served mostly cached data`). Either way, restart Xcode and run `refresh` once more before carrying on, and mention it in the MR if it fails again.

If it fails (Xcode not starting, a control not found after an Xcode update), don't try to fix the script in this run. Note the error for the notification and continue: `status` in step 4 says how stale the data is.

## 4. Report

```
python3 scripts/crashes.py status
python3 scripts/crashes.py report -o docs/crashes/LATEST.md
```

## 5. Triage "Needs attention"

Work through every row of "Needs attention" in LATEST.md, for iOS and tvOS. The logs are under `~/Library/Developer/Xcode/Products/com.windscribe[ (tvOS)]/Crashes/Points/<signature>.xccrashpoint/`; prefer the `LocallySymbolicated` copies. Read at least one log per signature before deciding anything, and pick one whose `Version:` line is a covered release, because a signature's newest log can be from a years-old version.

Go by the crashed thread, not by the signature's name. Apple names a signature after one frame, often on another thread or unsymbolicated, so one crash can show up as several differently named signatures (`pthread_cond_wait_trampoline`, `UIEventFetcher`, …), and `NO_CRASH_STACK` buckets mix unrelated reports. When the crashed thread has no frame of ours, check the `Last Exception Backtrace` and what thread 0 was doing. If that still names nothing of ours, file it under the unattributed family rather than guessing.

- **untriaged**: find the crashing thread's first frame in our code and decide which family in [TRACKER.md](TRACKER.md) it belongs to. Add a row there with status `open`. If no family fits, start one with a `###` heading, the next free letter, and a two-line description of the mechanism. Jailbreak tweaks and other code we don't ship go under X with status `external`.
- **still crashing after fix in X**: set the row back to `investigating` and add to its notes what the new logs show (version, build, how the stack differs from before).
- **new in X**: the newest version introduced it. Triage it like untriaged, and lead the MR summary with it.

Don't mark anything `fixed` or `verified` unless the evidence is in the repo. `fixed` needs the first App Store build that carries the fix: the fix's merge commit must be an ancestor of that version's `origin/release-branch-<version>`, and the build number is that branch's successful Deploy-iOS-Release pipeline IID. The report only covers the last 3 releases; crashes on older versions need no action.

## 6. Archive

`python3 scripts/crashes.py archive`. Note how many logs it uploaded.

## 7. Merge request

Commit TRACKER.md and LATEST.md, push the branch, and open the MR:

```
glab mr create --target-branch main --title "Weekly crash triage <ISO week>" --assignee andre --label "zero crash target" --yes --description "..."
```

The description holds:
- one line per platform: crashes in the last 14 days, and the change since last week's LATEST.md on `main`
- each "Needs attention" row and what you decided for it
- anything that went wrong: refresh errors, stale data, logs you could not read

## 8. Notify

Always, as the last step:

```
superset notifications show "Weekly crash triage" --body "<MR link and the number needing attention, or what stopped the run and the commands to fix it>"
```
