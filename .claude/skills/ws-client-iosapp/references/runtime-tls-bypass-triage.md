# Runtime TLS-bypass failure triage

Use when the app shows the runtime SSL warning, the user allows the bypass, but the retried login/signup/API operation still fails.

## Separate certificate bypass from content blocking

`setIgnoreSslErrors(true)` disables certificate verification; it does **not** force a network appliance to forward the original request.

Classify the network behavior first:

- **Forwarding TLS interceptor:** re-signs the upstream certificate and forwards the real API response. Ignoring certificate errors may recover.
- **Active blocker/captive page:** terminates TLS and returns its own block page, redirect, or denial payload. Ignoring certificate errors merely permits that substituted response; it cannot make the Windscribe API call succeed.

A router that “intercepts SSL to show a block page” is an active-blocking test, not a valid success-path test for certificate bypass. Use an authorized forwarding MITM proxy for positive-path QA.

## Trace the complete retry

1. Confirm the failing endpoint and caller (for example, authentication token retrieval before login).
2. Confirm the first WSNet result is `kFailoverFailed` and the runtime prompt owns that call.
3. Confirm allow calls `setIgnoreSslErrors(true)` on the relevant WSNet API object(s).
4. Confirm WSNet resets/re-enters failover discovery where required by the bundled WSNet version.
5. Confirm the original operation is invoked again after the bypass change.
6. Classify the retry result:
   - valid Windscribe JSON: recovery worked;
   - non-Windscribe HTML/JSON, redirect, or malformed payload: interception/block page remains;
   - immediate `kFailoverFailed` before the ignore-state log: investigate async ordering/acknowledgement;
   - repeated invalid-response/failover exhaustion after ignore-state is enabled: network policy is still blocking the API.

For the bundled WSNet binary, identify its exact version from binary metadata/strings and inspect the matching source tag rather than current `master`. Verify `ServerAPI::setIgnoreSslErrors`, failover reset behavior, request queueing, and invalid-response handling at that tag.

## Misleading authentication errors

Authentication screens may prepend a generic message such as “Authentication Token retrieval failed” to any thrown transport error. If `Errors.failOverFailed.description` is empty, the UI can show only that prefix, making a connectivity failure look like an authentication defect.

Trace:

`Login/SignUp ViewModel -> authTokenLogin/authTokenSignup -> APIManager -> APIUtil.makeApiCall -> WSNet callback`

Do not diagnose token generation or credentials solely from the wrapper text. Check the underlying WSNet return code and response classification.

## Decisive log sequence

A successful state transition followed by continued blocking usually contains:

- `ServerAPI_impl::setIgnoreSslErrors, true`
- `ServerAPI_impl::resetFailover`
- the retried endpoint name
- invalid-response or failover-probe failures
- final all-failovers-failed result

If private logs are unavailable, label the conclusion as code-backed/probable and request only the minimal sanitized lines around these events. Do not expose customer identifiers, tokens, request bodies, or full private logs.

## Product disposition

Distinguish two outcomes:

- **Recovery limitation:** an active block page cannot be bypassed by ignoring TLS verification; another transport such as Emergency Connect or a working anti-censorship route is required.
- **UX defect:** after the user allows the bypass and the retry still cannot reach valid API data, surface a restrictive-network/still-blocked error rather than a generic authentication-token failure.
