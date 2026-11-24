# Test plan template

Copy everything below the line into a comment on the GitLab issue, or attach it as a document. Write it **after the implementation approach is agreed and before any code**: by then we know which parts of the code change, so we can plan for what else they touch. Get it approved on the issue before starting.

Rules that apply to every plan:

- **No credentials.** The repo and its issues are mirrored publicly. Refer to test accounts by their Keychain label (`free-prod`, `pro-prod`, `pro-staging`…), never by email or password.
- **Production by default.** Say so in *Environment* when an issue needs staging; mostly that's purchases.
- **Simulator first.** Use a physical device only for what the simulator can't do: VPN connect/disconnect, real purchases, push. A device run needs the device owner's go-ahead at the time.
- **Neighbour checks are not optional.** Use [IMPACT_MAP.md](IMPACT_MAP.md) to find what the change can trigger indirectly, and add those areas even when the issue doesn't mention them.

---

## Test plan: <issue title> (#<issue>)

**Change under test:** one or two lines on what the code will do differently, and the files or areas it touches.

**Environment**
- Platform and runner: iOS simulator (<device, OS>) / tvOS simulator / device (needs go-ahead)
- Build: `Windscribe-Debug` (production API) / `Windscribe-Staging` (staging API)
- Account: `<keychain label>`, plus what state it needs (free, pro, out of data, expired…)
- Network setup: normal / through the debug proxy with `<mitmproxy script>` / offline / network switch

**Spec rows**: the rows in `docs/functional-spec/` or `docs/VPN_CONNECTION.md` this change touches (`AUTH-12`, `VPN-34`…), and whether each is checked as is, changed, added or removed.

**Direct checks**: what the issue asks for. One row per check, each one observable. Name the spec row in the Steps when there is one.

| # | Steps | Expected result | Runs on | Evidence |
| --- | --- | --- | --- | --- |
| 1 | | | simulator | screenshot / log line / captured API call |

**Neighbour checks**: areas the change can affect indirectly, taken from IMPACT_MAP.md. Name the chain that links them, so a reviewer can tell why each row is here.

| # | Why (chain from the impact map) | Steps | Expected result | Runs on |
| --- | --- | --- | --- | --- |
| N1 | e.g. session refresh → location list reload | | | |

**Failure and edge cases**: errors, empty or slow responses, offline, app backgrounded mid-flow, logout during the operation. Use the debug proxy to force responses where possible.

| # | How it is forced | Expected result |
| --- | --- | --- |
| E1 | | |

**Not covered, and why**: anything deliberately left out (needs a device we don't have, needs a real purchase…), so nobody assumes it was tested.

**Impact map updates**: chains discovered while planning that IMPACT_MAP.md doesn't list yet. Add them in the same MR.

**Spec updates**: rows to add, change or strike in `docs/functional-spec/` or `docs/VPN_CONNECTION.md`. Done in the same MR.

---

## Results (posted on the MR after the code is done)

| # | Result | Evidence |
| --- | --- | --- |
| 1 | pass / fail / blocked | link or attachment |

Build tested: `<scheme> <commit>`, on `<device / simulator, OS>`. List anything that failed or was blocked, with what happened.
