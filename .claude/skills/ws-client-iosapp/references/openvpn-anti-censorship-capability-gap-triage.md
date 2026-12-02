# OpenVPN Anti-Censorship Capability-Gap Triage

Use this when iOS OpenVPN connects normally with Anti-Censorship disabled but stalls or times out after Amnezia-style `I*`, junk-packet, or related directives are enabled.

## Do not stop at generated-profile inspection

Seeing a directive in the generated OpenVPN profile proves only that the app emitted it. Trace the complete capability chain:

1. Anti-Censorship preference and selected server-supplied profile;
2. app-side profile generation and quoting/escaping;
3. PacketTunnel parsing and option forwarding;
4. the exact bundled OpenVPN v3 library's parser and runtime implementation;
5. packet emission and server reply on an authorized capture;
6. NetworkExtension state transition, timeout, and cleanup.

A syntactically plausible profile is not proof that OpenVPN v3 implements the directive. If the library ignores, rejects, or never emits the configured packet, app-only changes cannot make the tunnel connect.

## Precedent (#1095)

`iosapp#1095` added only app-side generation of Amnezia-style `I` packets; OpenVPN stayed connecting until the matching OpenVPN v3 library support was ported. Generated config, bundled-library capability, and server behavior are separate gates.

## Parser and pin false positives

Do not treat a dependency pin that only raises OpenVPN3 `ProfileParseLimits::MAX_LINE_SIZE` as I-packet support. The runtime still needs explicit `i1`-`i5` option consumption, packet-spec parsing, and pre-connect UDP emission. A prior OpenVPN3 customization made unknown options non-fatal, so a physical-device connection can succeed while every I-packet option is merely logged and ignored; require source symbols plus packet-emission evidence.

OpenVPN3 inline blocks require the opening tag, payload, and closing tag on separate lines. A generated one-line value such as `<i1><b ...></i1>` is not an `i1` directive: with spaces it tokenizes under a different directive name, and a no-space value such as `<i5>tail</i5>` can be treated as an unclosed inline option. If the port consumes ordinary directives, emit the reviewed cross-platform shape `i1 "<b ...>"` and raise the bounded line limit as needed. Probe the exact pinned parser rather than updating a string-only app test to whatever output happens to be generated.

When sanitizing packet specs, do not use a general Unicode whitespace predicate if the output must remain one config line. Preserve only the separators the packet grammar accepts (normally ASCII space/tab); reject or remove CR/LF so server-supplied values cannot split into additional profile lines.

## Evidence matrix

Capture the same build/network/location/protocol/port twice, changing only Anti-Censorship:

| Gate | Disabled control | Enabled attempt |
|---|---|---|
| Generated option set | Record | Record exact option names, not private payload bytes |
| OpenVPN v3 parse result | Record | Confirm accepted/rejected/ignored |
| Packet emission | Record | Confirm expected pre-handshake or handshake packet left device |
| Server response | Record | Confirm reply, reset, or silence |
| NetworkExtension state | Record | Connecting/connected/stopping/error with attempt timestamps |
| Cleanup before retry | Confirm | Confirm |

Do not paste full `I*` packet payloads, VPN credentials, endpoints, or private logs into issues or chat. Summarize field names, lengths, parser results, and packet-direction evidence.

## Classification

- **App emits malformed quoting/escaping:** app repository defect.
- **App emits valid syntax but bundled OpenVPN v3 lacks support:** library capability gap; app-only MR remains blocked.
- **Library emits packet but server does not reply:** verify server/profile compatibility and network censorship behavior.
- **Reply arrives but NetworkExtension remains connecting:** trace tunnel-provider state/lifecycle separately from the anti-censorship transport.
- **Disabling Anti-Censorship works:** isolates the transformed path, but does not by itself distinguish app generation, library support, server profile, or network filtering.

## Verification

Use a physical device and the exact shipped library pin. Simulators cannot prove NetworkExtension tunnel behavior. Require one uninterrupted control attempt and one uninterrupted enabled attempt through timeout or success; do not infer “no new handshake” from a log that ends early or from UI state alone.