# Testing changes

Every issue is verified against a written test plan before its MR merges. The plan is usually run by an agent: on the iOS or tvOS simulator by default, and on a physical device only when the change needs one. This folder holds the process and the tools it uses.

| File | What it's for |
| --- | --- |
| [TEST_PLAN_TEMPLATE.md](TEST_PLAN_TEMPLATE.md) | The template every issue's plan follows |
| [IMPACT_MAP.md](IMPACT_MAP.md) | What triggers what in the app, for picking neighbour checks |
| [`../functional-spec/`](../functional-spec/README.md) | What the app does, section by section, as ID'd rows: the source for direct checks and harnesses |
| [`../VPN_CONNECTION.md`](../VPN_CONNECTION.md) | The connection's behaviour and how to test it (router recipes, smoke set) |
| [`scripts/test-account.sh`](../../scripts/test-account.sh) | Test accounts from the macOS Keychain |

## The process

1. **Agree the approach.** Discuss how the issue will be solved on the issue itself, until we know which parts of the code it touches.
2. **Write the test plan** from [TEST_PLAN_TEMPLATE.md](TEST_PLAN_TEMPLATE.md), and post it on the GitLab issue as a comment or an attached document, **before any code**. Besides the direct checks, it includes neighbour checks, found through [IMPACT_MAP.md](IMPACT_MAP.md): areas the change can affect indirectly, like a session refresh that also reloads the location list. Get it approved on the issue.
3. **Implement.** Keep the plan current if the approach changes on the way, and say so on the issue.
4. **Run the plan** against the finished build, and post the results with evidence (screenshots, log lines, captured API calls) on the MR. A failed or blocked check is reported as such, never left out.
5. **Update the impact map** in the same MR with any coupling the work turned up.
6. **Update the spec** in the same MR: the rows in [`../functional-spec/`](../functional-spec/README.md) (or [`../VPN_CONNECTION.md`](../VPN_CONNECTION.md) for the connection) that the change adds, changes or removes. See "Keeping it current" in the spec's README.

## Where checks run

- **Simulator** (default): everything except what's below. iOS and tvOS both build for the simulator: WSNet and Proxy ship simulator slices.
- **Physical device**: VPN connect/disconnect and anything inside the tunnel extensions (the Network Extensions don't run in the simulator), real in-app purchases, and push notifications. Ask the device's owner before every device run, because devices are personal phones until we have a dedicated test machine.

## Environment

Production is the default: build `Windscribe-Debug`. Use `Windscribe-Staging` (staging API) only when the issue calls for it, mostly for purchases. The plan's *Environment* section says which.

## Test accounts

The repo is mirrored publicly on GitHub, so **credentials never go into the repo, issues, MRs or logs**. Accounts live in each tester's macOS login Keychain and are referred to by label everywhere else:

| Label | Meaning |
| --- | --- |
| `free-prod` | Free account on production |
| `pro-prod` | Pro account on production |
| `free-staging`, `pro-staging` | The same on staging |

Add a label for any other state a plan needs, such as `expired-prod` or `out-of-data-prod`, and list it here.

```sh
scripts/test-account.sh add pro-prod          # prompts for the username and password
scripts/test-account.sh list                  # labels stored on this Mac
scripts/test-account.sh username pro-prod     # print the username, to type into the login form
scripts/test-account.sh type pro-prod         # type the password into the simulator's focused field
```

No command prints a password. `type` passes it from the Keychain to [Cua Driver](https://cua.ai/docs/cua-driver) on stdin, so it never shows up in a command line, an agent transcript or a log.

## Unit tests

```sh
fastlane test     # what CI runs: the WindscribeTests scheme on the iPhone 17 Pro simulator
```

Or run the `WindscribeTests` scheme from Xcode. New test files use Swift Testing (see `WindscribeTests/Features/AboutTests.swift`); existing XCTest files stay as they are.

## Accessibility identifiers

Agents find controls by accessibility identifier, so every new or changed view should set one, in the `screen.element` style the Neo screens use (`account.container`, `account.resendEmail`). Most of `neo-5.0` already has them; legacy screens get them as they are touched.
