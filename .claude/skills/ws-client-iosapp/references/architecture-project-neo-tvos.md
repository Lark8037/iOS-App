# Architecture, Project Neo, and tvOS

Read `AGENTS.md` and the Neo docs it lists, from the branch being changed (`main` docs lag `neo-5.0`). Swinject is retired on `neo-5.0` but still present on `main`. Never mass-migrate legacy screens or apply Neo lint rules outside their intended paths.

iOS, tvOS, tunnel extensions, AppIntents and widgets share code but have separate runtime, signing and navigation constraints. Composition: `AGENTS.md` › Dependency injection on the branch being changed. For `project.pbxproj` edits use the `xcode-project-file-edits` skill.

## Neo tvOS composite screens

The tvOS Home plan is `docs/neo/plans/M9-tvapp-main-screen.md` (component tree, focus and Back rules, same-node no-op). Guardrails: ND-008, ND-010, ND-012. The plan is mutable design state; source wins.

When tvOS visuals are explicitly temporary, split the work into design-independent scaffolding (target membership, capability seams, shared VM intents, focus semantics, tests) and deferred rendering (palette, assets, spacing, motion, root cutover).

Verify idempotency across the full path, not at one convenient guard:

`card intent → browser VM → selection capability/adapter → selection manager/store → VPNConnecting → connection repository/orchestrator → VPN manager/configuration`

A selection manager may skip rewriting the same target yet still emit an update, while its caller issues `connect()` anyway. For a **connected + press current node = no-op** invariant, prove there is no selection mutation, disconnect, reconnect, or duplicate recents write. Test it at the shared intent/service seam, not in `NodeCardView`.
