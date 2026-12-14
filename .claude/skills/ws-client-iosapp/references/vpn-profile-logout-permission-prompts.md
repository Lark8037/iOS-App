# VPN profile logout permission prompts

Use when logout/session invalidation unexpectedly triggers iOS’s **“Would Like to Add VPN Configurations”** authorization flow, especially after an app update or reinstall.

## Source and build attribution

- Map the reported App Store/TestFlight build to its exact commit (see `testing-ci-release.md`, "Mapping a build number to a commit") before reading current code.
- Compare the exact shipped SHA with the current logout/profile-cleanup code and the MR that introduced it. Do not call an issue a regression merely because it was previously marked QA-verified; prove whether the reported build contains the same implementation.

## Trace the complete cleanup path

Follow:

1. every manual and session-invalid logout caller;
2. `SessionManager.logoutUser()` and any unstructured cleanup tasks;
3. profile enumeration (`NETunnelProviderManager.loadAllFromPreferences()` and `NEVPNManager.shared().loadFromPreferences()`);
4. tunnel stop, on-demand disable, `saveToPreferences()`, and `removeFromPreferences()` ordering;
5. manager caches and reload triggers;
6. errors and whether a failed profile remains visible to the next logout.

A user making no connection attempt in the current session does **not** imply there are no profiles. An update/reinstall path can expose persisted profiles from an earlier build. Cleanup that loads those profiles and calls `saveToPreferences()` is still performing a VPN configuration authorization operation during logout.

## Important pitfall

Do not assume “modifying an approved profile is prompt-free.” A logout implementation that unconditionally clears flags and calls `saveToPreferences()` before removal can itself trigger the system authorization flow, even though the user did not connect. Changing profile enumeration or removing a competing disconnect call does not eliminate this trigger if the pre-removal save remains.

Avoid `try?` across the whole cleanup sequence. If save or removal fails silently, the stale profile remains and the prompt can recur. Repeated prompts can also mean several persisted profiles are being processed separately; log minimized profile type/status and each operation result to distinguish these cases without exposing server addresses or credentials.

## Minimal fix shape

Prefer the smallest operation sequence that satisfies the actual state:

- For an inactive persisted profile being deleted, do not save it merely to remove it.
- For an active/connecting/reasserting profile, stop the tunnel and remove the profile with a deliberate, verified order. Add a pre-removal save only if real-device evidence proves it is required to prevent on-demand reconnection; handle and log its failure explicitly.
- Clear the matching in-memory cache only after confirmed removal, then reload once.
- Keep logout presentation and unrelated session cleanup out of the patch.

When the minimal fix is explicitly requested, make the first MR remove only the demonstrated authorization trigger and preserve the existing stop/remove path. Do not bundle cache-lifetime changes, new logging APIs, dependency seams, or speculative On-Demand coordination unless the current evidence shows they are required for the prompt fix. Record those as follow-up risks instead of inflating the patch.

Because `NEVPNManager` behavior and the authorization sheet cannot be proven by simulator-only unit tests, place sequencing/error handling behind the narrowest practical app-owned seam and test observable operation order there. Real-device validation remains mandatory.

## Real-device QA matrix

At minimum verify:

1. update from a build that already has one or more Windscribe profiles;
2. login, browse without connecting, logout;
3. allow or dismiss any authorization sheet, then repeat login/no-connect/logout;
4. no existing profile versus inactive IKEv2, WireGuard, and OpenVPN profiles;
5. active and on-demand-enabled profiles;
6. session-invalid logout as well as manual logout;
7. profiles are actually absent from iOS Settings after successful cleanup;
8. a later explicit connection still creates/configures the required profile.

Lesson (#1124): a first fix that improved enumeration and removed a concurrent disconnect still kept an unconditional pre-removal `saveToPreferences()` and swallowed cleanup errors; audit both.