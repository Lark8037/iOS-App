# Cross-platform product contracts — iOS owner view

Implementation belongs to this repository. Compare the companion Android client source only to establish intentional product parity; preserve platform-specific VPN, lifecycle, billing, UI and runtime mechanisms. Current source/device behavior outranks the retained historical contract.

## Behavior parity

Use only for product behavior that intentionally spans Android and iOS; implementation belongs in the exact repo skills. Hashed login trims only the hash input at submit/validity boundaries—normal passwords may contain spaces. Contact `"Humans"`/Garry KB flows keep the mobile form, send only issue/message text in `yo_garry`, avoid support-ticket submission and raw-text logging, and require platform-localized copy/navigation. At the audited iOS head legacy and Neo view models still concatenated subject plus message; treat that as implementation drift, not the desired shared contract.

Always-on and Allow LAN are platform mechanisms, not one generic feature: Android relies on OS Always-on/lockdown; iOS applies NetworkExtension policy while connected and may clear it on manual disconnect. Verify live platform code/device behavior before promising parity.

## Mobile rollout and growth-parameter verification

For cross-platform questions such as “what rolled out when?” or “what are the current prompt parameters?”, separate four evidence layers:

1. **Implementation:** identify the feature commit/MR and trace the exact iOS and Android call paths.
2. **Release mechanics:** distinguish merge time, release-build/TestFlight upload, Play internal-track publication, tag/Nexus publication, and public-store rollout. None proves the others.
3. **Deployed client:** identify the deployed release from tags and deploy jobs, then inspect that exact release branch/tag. Diff the relevant file against the default branch before claiming current parameters.
4. **Runtime policy:** client capability does not prove server-side behaviour; confirm that with the backend team.

For rollout dates, label the evidence precisely: “merged”, “release build uploaded”, “internal track”, or “public release”. None of these is an exact App Store/Play Console publish timestamp.

For rate/review prompts, report the complete eligibility contract rather than only headline numbers:

- event that evaluates eligibility (for example a validated connection versus app/user-state observation);
- usage and account-age comparison, including strict `>` versus inclusive `>=`;
- cooldown comparison and what event writes the timestamp;
- account-status or connection-count gates;
- flavor/platform exclusions such as an F-Droid no-op;
- native-store suppression/caps and any app-owned fallback.

Current values are mutable; always read the exact deployed ref.
