# Release merge-back and tagging

- Branches: `release-branch-<x.y.z>` (iOS), `release-tvos-<x.y.z>` (tvOS). Tag convention: annotated `v<x.y.z>` / `tv-v<x.y.z>` with the message "Release version ...", pointing at the release-branch head.
- Release fixes usually already landed on `main` through their own MRs, so the merge-back is a `--no-ff` merge that only records ancestry. Do a trial `--no-commit` merge first, resolve conflicts to `main` (which has newer `Config.xcconfig` versions etc.), and prove the final tree equals `origin/main^{tree}`. Developers can push to `main`, but push the merge and tags only when the requester asks.
- If the release branch has changes that are not on `main`, stop and ask instead of resolving blind.
- Check for existing tags first. A lightweight unprefixed tag (e.g. `3.14.2`) may already exist. Leave it alone and add the conventional tag.
