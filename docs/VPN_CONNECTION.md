# VPN connection: behaviour and test spec

The connection is the most important part of the app. This document is **the contract for how it
behaves** and **the source for testing it**. It doesn't belong to any one screen: Home, the location
lists, Preferences, Shortcuts, the widget and the OS all drive the same connection.

It treats the connection as a **black box**. You give it commands ("connect to location X with
protocol Y"). It reads its settings and the device's situation, moves through a small set of states,
and ends in one of a few outcomes the user sees. It also writes a log that has to explain afterwards
what happened and why.

```
                ┌──────────────────────────────────────────────┐
  Commands ───▶ │                                              │ ───▶ State (what the user sees)
  Settings ───▶ │              VPN connection box              │ ───▶ Prompts / alerts / screens
  Context  ───▶ │                                              │ ───▶ Log (what happened and why)
                └──────────────────────────────────────────────┘
                         ▲                         │
                         └── the OS (Network Extension, auto-connect rules)
```

It describes behaviour **as it is today on `main`** (including the #1249 foreground fixes), not how
the classes are split up. Rows marked ⚠ are behaviour that looks wrong or is undecided; they're
collected in [§17](#17-known-gaps-and-open-questions). **When you change the behaviour, update this
file in the same MR**, and the test that carries the row's ID.

## Contents

1. [How to use this document](#1-how-to-use-this-document)
2. [The black box: inputs and outputs](#2-the-black-box-inputs-and-outputs)
3. [States, and what each command does in each state](#3-states-and-what-each-command-does-in-each-state)
4. [Protocols and how they relate](#4-protocols-and-how-they-relate)
5. [What you can connect to](#5-what-you-can-connect-to)
6. [Settings: what they change and when](#6-settings-what-they-change-and-when)
7. [Ways a connection starts](#7-ways-a-connection-starts)
8. [What happens when you connect](#8-what-happens-when-you-connect)
9. [Which protocol, which server](#9-which-protocol-which-server)
10. [What can go wrong](#10-what-can-go-wrong)
11. [Recovery: retry, then switch protocol](#11-recovery-retry-then-switch-protocol)
12. [Network situations](#12-network-situations)
13. [Account situations](#13-account-situations)
14. [While connected](#14-while-connected)
15. [When the app isn't running](#15-when-the-app-isnt-running)
16. [Logging: knowing what went wrong (or right)](#16-logging-knowing-what-went-wrong-or-right)
17. [Known gaps and open questions](#17-known-gaps-and-open-questions)
18. [Testing it](#18-testing-it)
- [Appendix: where the behaviour lives](#appendix-where-the-behaviour-lives)

---

## 1. How to use this document

- **To learn how the connection should behave:** read §2–§15 in order. The prose says what happens;
  the tables are the precise rules.
- **To test it:** every rule is a row with a stable **ID** (`VPN-34`). A test carries the ID in its
  name, so a failing test points at the rule. §18 has the fixtures, the router recipes that force
  each failure, the evidence to collect and a smoke set to run first.
- **To change it:** change the row and its test in the same MR. A removed rule keeps its ID, struck
  through. New IDs are added at the end of their range.

Rows read as *given → when → then*. The **Run** column says where a row can be checked:

| Code | Where | Notes |
| --- | --- | --- |
| **U** | Unit test with fakes | Policy: protocol order, server choice, failure classification, retry and failover decisions, on-demand rules, settings → profile |
| **S** | Simulator | UI only: popups, alerts, Home state before connecting. No tunnel: Network Extensions don't run in the simulator |
| **D** | Device | Anything with a real tunnel. **Ask the device owner first** |
| **N** | Needs a server-side state | Special account (out of data, key limit) or server condition |

IDs were handed out in batches, so the number doesn't tell you the section; a new row takes the
next free number. A cell reading "see VPN-nn" repeats a rule defined elsewhere for context.

The rest of the app's behaviour (screens, popups, preferences) is in the
[functional spec](functional-spec/README.md), whose rows point here for anything connection-related.

---

## 2. The black box: inputs and outputs

### Commands

| Command | Meaning |
| --- | --- |
| `connect(target, protocol, trigger)` | Connect. **target** is a location, best location, favourite, static IP, custom config or the emergency config (§5). **protocol** is one of six, each with a port; normally "the first in the list" (§9). For a custom config the file decides. **trigger** is `user`, `failover` or `emergency` and decides how much the box checks and retries |
| `disconnect()` | Stop any tunnel on every profile; turn off kill switch and auto-connect so the OS doesn't bring it back. Profiles stay installed. The real IP comes back and the protocol list resets |
| `changeLocation(target)` | Save the new target. Connected → reconnect there, even on the same protocol. Disconnected → connect there. Busy → a "still connecting" alert |
| `changeProtocol(protocol)` | From the protocol popup or the failover countdown. The protocol goes to the front of the list and the box reconnects |
| `test()` | When the app comes to the foreground while connected: is internet working through the tunnel? Repair if not (§14) |

A new `connect` or `disconnect` cancels the one in progress.

### Settings (chosen by the user)

Connection mode (Auto/Manual), manual protocol and port, per-network auto-secure and preferred
protocol, kill switch, Allow LAN, anti-censorship (and its configuration), custom DNS, IPv6 egress,
custom SNI, pinned IP per location, forced server, hydra profile. What each one changes, for which
protocol and when: §6.

### Context (the situation, not chosen in the moment)

- The **network**: online or offline, Wi-Fi name or cellular, private or public local address,
  whether the API is reachable (§12).
- The **account**: logged in, Free or Pro, data left, banned, session valid, purchased locations (§13).
- The **server list**: locations, servers, weights, servers being drained.
- What the box **remembers**: the protocol that last worked (12 h), protocols that just failed,
  servers that just failed in this location, the last profile started, the connection count.
- Whether a **tunnel is already running**, possibly one the OS started without the app.

### Outputs

- A **state** (§3) shown on Home, in the widget, and to Shortcuts.
- A **user outcome** when something fails: Prompt, Alert, Protocol switch, Logout or Silent (§10).
- **Side effects:** the IP shown, the connection count and its prompts, "set as preferred" offers,
  the auto-connect rules installed in the OS, the widget data in shared storage.
- A **log** that explains the attempt (§16).

---

## 3. States, and what each command does in each state

```mermaid
stateDiagram-v2
    [*] --> Disconnected
    Disconnected --> Connecting: connect
    Connecting --> Testing: tunnel is up
    Testing --> Connected: internet works through the tunnel
    Connecting --> Disconnected: failed / cancelled
    Testing --> Disconnected: no internet through tunnel
    Connected --> Connecting: reconnect (location / protocol / network change)
    Connected --> Disconnecting: disconnect
    Disconnecting --> Disconnected
    Disconnected --> Connected: OS auto-connect / Shortcut (no Testing step)
```

| State | Meaning | User sees on Home |
| --- | --- | --- |
| **Disconnected** | No tunnel | "OFF", the real IP, the next protocol and port, connect button without a ring |
| **Connecting** | A connect is in progress, including tearing down the old tunnel and retrying another server | Animated dots, spinning ring, the connecting sound if set |
| **Testing** | Tunnel up; checking internet through it | Dots, static ring |
| **Connected** | Tunnel up and verified (not verified if the OS or a Shortcut started it) | "ON" in green, VPN IP, protocol and port, the connect sound if set |
| **Disconnecting** | Stopping | "OFF" |
| *Invalid* | The OS reports a broken profile | Treated as Disconnected |

Side states:

- **Protocol switch pending:** a connect failed and a 10 s countdown to the next protocol is running
  (the protocol-switch popup is up).
- **Configuring / disabling:** the app itself is driving a connect or disconnect. The UI shows
  Connecting or Disconnecting whatever the OS reports, and background checks hold back.
- **Emergency connection:** connected through emergency connect.

### Commands by state

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| VPN-70 | Disconnected | Connect button | Connect (account checks first, §10.1) | D |
| VPN-71 | Connecting | Connect button | Disconnect: the attempt is cancelled | D |
| VPN-72 | Connected | Connect button | Disconnect | D |
| VPN-73 | Disconnecting | Connect button | Disconnect again (no-op in effect) | D |
| VPN-74 ⚠ | Connecting or disconnecting | Tap a location | Alert "Connecting" / "Disconnecting", no change. The All list says "Connecting" even while disconnecting | D |
| VPN-75 | Disconnected | Tap a location | Saved as target **and connects** | D |
| VPN-76 | Connected | Tap a location | Reconnects there, same protocol | D |
| VPN-77 | Protocol countdown running | User starts a connect | The countdown stops; the user's connect runs | D |
| VPN-78 | Connected | Pick a protocol in the change popup | Reconnects with it | D |
| VPN-79 | Disconnected | Connect, then disconnect within 1 s; or connect A then tap B mid-connect | Ends Disconnected / "Connecting" alert; no stray profile left enabled | D |

---

## 4. Protocols and how they relate

Six protocols the user can pick, served by **three system VPN profiles**. Only one profile is
enabled at a time: connecting with one stops and disables the other two, so their auto-connect rules
can't fight.

| Protocol | System profile | Runs in | What it is |
| --- | --- | --- | --- |
| **WireGuard** | WireGuard (`NETunnelProviderManager`, tag "WireGuard") | `WireGuardTunnel` extension | WireGuard with a per-device key registered through the API. With anti-censorship on, AmneziaWG obfuscation parameters from the server are added |
| **IKEv2** | IKEv2 (`NEVPNManager.shared`) | iOS itself | IPsec IKEv2 with username/password credentials |
| **UDP** | OpenVPN (`NETunnelProviderManager`, tag "OpenVPN") | `PacketTunnel` extension | OpenVPN over UDP |
| **TCP** | OpenVPN | `PacketTunnel` | OpenVPN over TCP |
| **Stealth** | OpenVPN | `PacketTunnel` | OpenVPN over TCP, wrapped in TLS by a local proxy inside the extension |
| **WStunnel** | OpenVPN | `PacketTunnel` | OpenVPN over TCP, wrapped in a WebSocket by the same local proxy |

### Capability matrix

| | WireGuard | IKEv2 | UDP | TCP | Stealth | WStunnel |
| --- | --- | --- | --- | --- | --- | --- |
| On the wire | UDP | UDP 500/4500 (IPsec) | UDP | TCP | TCP + TLS | TCP + WebSocket |
| First port in the default list | 443 | 500 | 443 | 443 | 443 | 443 |
| Needs the API before starting | Key registration (when the key is missing or forced) | Credentials (cached, renewed on account change) | Credentials + server config | same | same | same |
| Start timeout | 20 s | 20 s | 30 s | 30 s | 30 s | 30 s |
| Extra retry | One forced key re-registration | Profile not ready: wait 2 s, once | — | — | — | — |
| Next-server retry on timeout / failed test | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Anti-censorship | AmneziaWG parameters | — | `udp-stuffing`, `tcp-split-reset` | same | same + proxy censorship flag | same + proxy censorship flag |
| Custom DNS | ✓ | — (row hidden in Manual IKEv2) | ✓ | ✓ | ✓ | ✓ |
| IPv6 egress setting | ✓ | — | — | — | — | — |
| Custom SNI | — | — | — | — | ✓ | ✓ |
| Hydra-fronted locations | Only protocol allowed | ✗ | ✗ | ✗ | ✗ | ✗ |
| Custom config | `.conf` | — | `.ovpn` (protocol from the file) | `.ovpn` | — | — |
| Emergency connect | — | — | ✓ | ✓ | — | — |
| tvOS | ✓ | ✓ (no fallback) | ✓ | ✓ | ✓ | ✓ |
| Status label comes from | the WireGuard profile | the IKEv2 profile | the **saved** `.ovpn`, not the running tunnel (#1216) | same | same | same |

What follows from that:

- **UDP, TCP, Stealth and WStunnel share one profile.** Switching between them rewrites that profile,
  so the running tunnel is stopped first. Because the label is read from the saved profile, check it
  against the extension's `Starting local proxy: type=` line.
- **WireGuard can need the API before connecting.** A dead tunnel can block the key request; the box
  drops the tunnel and retries the build once (#1249).
- **Ports come from the server port map.** The defaults above apply when the map has no entry.
- **Kill switch and LAN apply to every protocol on iOS.** tvOS has no kill switch.

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| VPN-27 | `free-prod` and `pro-prod`, each of the six protocols (Manual, or change protocol) | Connect | Connected; Home shows that protocol and port; the IP changes to the server's | D |
| VPN-29 | Connected on one OpenVPN protocol | Connect on another (e.g. UDP → Stealth) | Old tunnel stopped first; the label and the extension's proxy type agree | D |

---

## 5. What you can connect to

| ID | Target | How it's picked | What's different | Run |
| --- | --- | --- | --- | --- |
| VPN-60 | **Location** (a city) | Location list, search | Full flow; server picked in the location (§9) | D |
| VPN-61 | **Best location** | Row 0 of the list, or after first login | Saved as target and best location. Home says "Best Location" | D |
| VPN-62 | **Favourite** with a pinned IP | Favourites, or pinned from the IP menu | After connecting, asks the server to keep that IP. Failure stays Connected with "Could not pin IP", and the next connect skips pinning once | D |
| VPN-63 | **Static IP** | Static IP tab | A random server of that static IP, its own credentials, never hydra. Allowed when out of data, not when banned | D |
| VPN-64 | **Custom config `.ovpn`** | Config tab, file import | OpenVPN profile; protocol, server and port from the file; no server retry; no IP pinning; no account checks | D |
| VPN-65 | `.ovpn` that needs credentials, none saved | Tap it | Credentials popup; becomes the target only after submit. Unsaved credentials are gone after the connect | D |
| VPN-66 | **Custom config `.conf`** | Config tab | WireGuard profile from the file; otherwise as VPN-64 | D |
| VPN-67 | **Emergency config** | Welcome → Can't Connect? | OpenVPN UDP/TCP endpoints from the networking library, no API needed; no account checks, no kill switch, LAN allowed, no test step | D |
| VPN-68 | **Hydra-fronted location** | A location named in the imported hydra profile | WireGuard through the front entry only (§10.4) | D |
| VPN-69 | Target that left the server list | Connect | "Location not found" → the location list reloads, no connect | U |

---

## 6. Settings: what they change and when

**Saved only:** most settings are read when the profile is next built. They take effect at the next
connect, or when the OS restarts the tunnel on demand (the extension re-reads shared storage). A
change in Preferences **doesn't reconnect**, with the exceptions marked.

| Setting | Affects | Takes effect | Reconnects? |
| --- | --- | --- | --- |
| Connection mode, manual protocol and port | Protocol list (§9) | List rebuilt now, used next connect | No |
| Network's preferred protocol (protocol change) | Protocol list for that network | Now | **Yes, if connected** |
| Network auto-secure off | Auto-connect rules | Rules rebuilt now | **Disconnects** if it's the current network |
| Kill switch, Allow LAN | Profile (`includeAllNetworks`, `excludeLocalNetworks`) | Next connect | No |
| Custom DNS | WireGuard and OpenVPN tunnels | Next connect | No |
| Anti-censorship | WireGuard and OpenVPN configs, the proxy; the app's API traffic only after relaunch | Next connect | No |
| Server routing | Server list and session | Now | No |
| IPv6 egress | WireGuard | Next connect | No |
| Custom SNI | Stealth, WStunnel | Next connect | No |
| Hydra profile import/remove | Hydra locations | Now | **Yes**, if connected to a location whose routing changed |
| Forced server (`ws-force-node`) | Server choice | Next connect | No |

### Kill switch and Allow LAN (iOS)

| Local address | iOS | Kill switch | Allow LAN | Profile gets |
| --- | --- | --- | --- | --- |
| Private (RFC 1918) | 15.1+ | as set | as set | include-all = kill switch; exclude-local = Allow LAN |
| Private | 16+ | any | **off** | include-all forced **on** |
| Public (not RFC 1918) | 15.1+ | any | any | include-all **on**, exclude-local **off** |

So with both defaults off, all traffic is already tunnelled; the kill switch toggle only changes
something when Allow LAN is on. IKEv2 on iOS 16+ with kill switch on or LAN off uses the server's
hostname instead of its IP. A connect while the active profile has include-all on **disconnects
first** (otherwise the kill switch blocks the requests needed to prepare the next connection).

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| VPN-80 | Each row of the kill switch / LAN table | Connect, check local network access (e.g. a LAN printer), disconnect | Matches the table; internet works after disconnect | D |
| VPN-81 | Custom DNS set | Connect WireGuard, then an OpenVPN protocol, then IKEv2 | DNS applied for the first two; IKEv2 uses the server's DNS | D |
| VPN-82 | Anti-censorship on | Connect WireGuard, UDP, Stealth | WireGuard has the obfuscation parameters; OpenVPN config has the extra lines; the proxy starts with the censorship flag | D |
| VPN-83 | Custom SNI set | Connect Stealth and WStunnel | The proxy uses that server name | D |
| VPN-84 | IPv6 egress Auto, server supports IPv6 | Connect WireGuard | IPv6 used; IPv4 Only → not used | D |
| VPN-85 | Forced server set | Connect | That server, whatever the weights | D |
| VPN-52 | Connected | Change kill switch / LAN / DNS / anti-censorship | Nothing changes until the next connect or an OS restart of the tunnel | D |
| VPN-08 | Connected | Change protocol, port or mode in Preferences | List rebuilt, no reconnect; next connect uses it | U, D |

---

## 7. Ways a connection starts

| ID | How | Who | What's different | User gets | Run |
| --- | --- | --- | --- | --- | --- |
| VPN-14 | **Connect button** | user | The full flow, trigger `user` | Connected, or a failure outcome | D |
| VPN-15 | **Picking a target** (list, favourite, static IP, best location) | user | Reconnects even on the same protocol; connects from Disconnected too | Connected at the new target | D |
| VPN-16 | **Protocol switch popup** | user | Picked protocol to the front, trigger `user` | Connected on that protocol | D |
| VPN-17 | **Failover countdown ends** | app | Trigger `failover` | Next protocol, then "Set as preferred?" | D |
| VPN-18 | **Network change** | app | Only when the new network's preferred protocol differs from the current one | A short reconnect | D |
| VPN-19 | **Server drained** | app | Another server in the same location; disconnects if a downgraded account is on a Pro location | A short reconnect | D |
| VPN-20 | **Foreground with a dead tunnel** | app | Same target and protocol, another server, no protocol switch, no Connecting state on Home | Repaired, or Disconnected | D |
| VPN-21 | **Auto-secure (OS auto-connect)** | OS | No app involved; last saved profile; no test step | Connected after joining a network | D |
| VPN-22 | **Shortcuts / widget / Siri / URL scheme** | user, outside the app | Restarts the last saved profile as is: no new server, no retry, no switch, no account checks. Waits ~10.5 s | "Connected", "failed" or "took too long" | D |
| VPN-23 | **Custom config** | user | §5 | Connected, or credentials / auth failure | D |
| VPN-24 | **Static IP** | user | §5 | Connected | D |
| VPN-25 | **Emergency connect** | user, API unreachable | §5 | Connected, so the user can log in | D |
| VPN-26 | **Privacy accepted** after a blocked connect | app | Connects once accepted | Connected | D |

---

## 8. What happens when you connect

The steps for one `connect`. The user sees **Connecting** until step 7. The **Log** column is the
line to expect (tags `VPNLifecycle`, `WireguardLifecycle`; one `attempt_id` across the whole attempt).

| Step | What happens | Log |
| --- | --- | --- |
| 1. **Check** (skipped for emergency) | Privacy accepted; not out of data or banned; Free user not on a Pro location; custom config exists with credentials; online. Failure ends the connect with a prompt (§10.1) | `ConnectionViewModel` error line |
| 2. **Clear the way** | Kill switch on → take the current tunnel down first | — |
| 3. **Settle the protocol** | Hydra location → WireGuard, or refused (§10.4) | hydra decision line |
| 4. **Prepare** (≤ 30 s) | Pick a server (§9). WireGuard: register the key when needed, derive the tunnel address. IKEv2/OpenVPN: credentials. OpenVPN: server config patched for the server, proxy, anti-censorship. If this fails as "API unreachable" while one of our tunnels is up: drop the tunnel, try once more | `stage=attempt.start protocol=… connection_type=…`; `stage=wg_init.decision`; `stage=local_ip.generated`; `stage=config.built result=success` |
| 5. **Switch profiles** | Stop and disable the other profiles; save this one with kill switch, LAN, auto-connect rules, and **auto-connect always on** | `stage=config.persisted result=success` |
| 6. **Start and wait** | Start the tunnel; wait up to 20 s (WireGuard, IKEv2) or 30 s (OpenVPN), polling every 0.5 s; an early failure ends the wait | `stage=tunnel.start`; WireGuard extension `stage=provider.start origin=app`, `stage=provider.ready`; `stage=tunnel.connected result=success` |
| 7. **Test** (state Testing; skipped for emergency) | Fetch the IP through the tunnel | debug only today ⚠ |
| 8. **Pin the IP** if pinned | Failure keeps the connection, shows an alert | bridge API line |
| 9. **Connected** | Remember this protocol as working (12 h); clear failed servers; refresh the IP; count the connection (2nd → push primer, 5th → Siri, every 3rd → review check); after a failover on a known network without a matching preferred protocol, offer "Set as preferred" | `stage=attempt.end result=success` |

If anything fails after step 1, the box goes to §11.

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| VPN-28 | Connected | Disconnect | Disconnected; auto-connect and kill switch off so the OS doesn't reconnect; local IP back; latency re-pinged; protocol list reset | D |
| VPN-30 | Connected | Pick another location | Reconnects; one attempt id from start to end in the log | D |

---

## 9. Which protocol, which server

### Protocol: an ordered list, the first entry is "next up"

The base order comes from the server port map, by default **WireGuard → IKEv2 → UDP → TCP → Stealth
→ WStunnel**. When the list is rebuilt, these move to the front, **the last one winning**:

1. the protocol that last worked (forgotten after 12 h, or when the network type changes);
2. the Manual-mode protocol;
3. this network's preferred protocol, if enabled;
4. the protocol the user just picked in the popup;
5. the custom config's protocol, when a custom config is selected.

Protocols that just failed go to the **end**. Disconnecting resets the list.

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| VPN-01 | Nothing remembered, Auto | List built | Port-map order (default above) | U |
| VPN-02 | Auto, several of the five apply | List rebuilt | Front order as above, last wins | U |
| VPN-03 | A protocol just failed | List rebuilt | It moves to the end | U |
| VPN-04 | Manual mode | Connect | Only the chosen protocol and port; failure → "Switch to Auto?" (VPN-33) | U, D |
| VPN-05 | Network has preferred protocol on | Connect | Starts with it; on failure no protocol-switch popup | U, D |
| VPN-06 | User disconnects | — | List resets | U |
| VPN-07 | Wi-Fi ↔ cellular | — | Failover history wiped; the last-good protocol is forgotten | U |

### Server, within the chosen location

1. Ignore servers being drained.
2. A forced server (advanced setting) wins.
3. Otherwise the pinned server for the location (unless pinning is skipped this time).
4. Otherwise a **weighted random** pick, **skipping servers that already failed** in this location.
5. No server left → "no server", which leads to a protocol switch.

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| VPN-10 | Location with servers | Connect | The order above (seeded random in U) | U |
| VPN-11 | All servers failed or drained | Connect | "No server" → protocol switch | U |
| VPN-12 | — | Connect succeeds, or location / protocol changes | Failed-server list clears | U |
| VPN-13 | Favourite with a pinned IP | Connected | Pin requested; failure stays Connected with "Could not pin IP" | D |

---

## 10. What can go wrong

Every failure ends in one of five **user outcomes**:

| Outcome | What the user gets |
| --- | --- |
| **Prompt** | A screen or alert asking them to act: upgrade, accept privacy, enter credentials, replace a key |
| **Alert** | An explanation with nothing to fix in the app: no internet, auth failure, hydra entry down |
| **Protocol switch** | The popup with a 10 s countdown to the next protocol (§11) |
| **Logout** | The session is gone; back to Welcome |
| **Silent** | Stays Disconnected; the log has the reason |

### 10.1 Before anything starts

| ID | What went wrong | User outcome | Run |
| --- | --- | --- | --- |
| VPN-45 | Privacy not accepted | Prompt: privacy popup; connects once accepted | S |
| see VPN-101 | Out of data (not a static IP or custom config) | Prompt: out-of-data popup → upgrade | N |
| see VPN-102 | Free user, Pro location | Prompt: upgrade | S |
| see VPN-65 | Custom config needs credentials | Prompt: credentials popup | S |
| VPN-42 | Device offline | Alert: no internet | S |
| see VPN-69 | Location no longer exists | The location list reloads | U |
| see VPN-100 | Banned | Banned popup, no connect (static IP too) | U |

### 10.2 While preparing

| ID | What went wrong | Automatic action | Outcome if it still fails | Run |
| --- | --- | --- | --- | --- |
| VPN-36 | API unreachable / preparing takes &gt; 30 s | If one of our tunnels is up: drop it, retry once | Protocol switch | D |
| VPN-37 | WireGuard key registration or config fails | One forced re-registration | Protocol switch | D |
| VPN-38 | WireGuard key limit reached | Ask to replace the oldest key | Declined → Silent; accepted → connects | N, D |
| VPN-39 | First IKEv2 profile not ready | Wait 2 s, retry | — | D |
| see VPN-11 | No server left | — | Protocol switch | U |
| — | Missing credentials or server config | — | Protocol switch | U |

### 10.3 While starting and testing

| ID | What went wrong | Automatic action | Outcome if it still fails | Run |
| --- | --- | --- | --- | --- |
| VPN-31 | Tunnel not up within 20 s / 30 s | Server marked failed, **one retry on another server** (user connects only, not custom configs) | Protocol switch | D |
| VPN-32 | Tunnel up, no internet through it | Same | Protocol switch; custom config → Alert: auth failure | D |
| — | Tunnel stopped with an error (DNS, failed to start, bad config) | — | Protocol switch | D |
| VPN-40 | Tunnel reports an invalid session | — | Logout | D |
| VPN-41 | Account changed (expired, Free↔Pro) | — | Prompt: upgrade | D |
| see VPN-13 | IP pinning failed | — | Stays Connected, Alert: pin failed | D |

### 10.4 Hydra-fronted locations (fail closed)

A location named in a hydra profile is **only ever reached with WireGuard through its front entry**:
never another protocol, never a server's own address, never a fallback to another location.

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| VPN-86 | Hydra location, Auto | Connect with any protocol | Becomes WireGuard through the entry | D |
| VPN-43 | Hydra location, Manual non-WireGuard | Connect | Refused. Alert: "needs WireGuard" | D |
| VPN-44 | Hydra location, entry unreachable | Retries used up | Stays Disconnected; Alert: "couldn't connect through the entry". No protocol switch | D |
| VPN-87 | Hydra location | The OS restarts the tunnel | The tunnel also goes through the front | D |

### 10.5 Every protocol failed

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| VPN-35 | Auto | Every protocol fails in a row | The app disconnects, the list resets, and the "all protocols failed" screen offers Send Debug Log | D |

---

## 11. Recovery: retry, then switch protocol

```
connect fails
  │
  ├─ retryable? (timeout, no internet through tunnel, WireGuard registration, IKEv2 not ready)
  │     └─ one more attempt (another server, or a fresh registration) ── success → Connected
  │
  ├─ needs the user? (upgrade, privacy, credentials, logout, offline, hydra) → prompt/alert, stop
  │
  └─ otherwise → protocol failover:
        ├─ network has a preferred protocol  → stop (no popup)
        ├─ Manual mode                       → "Switch to Auto?", stop
        ├─ no protocols left                 → "all protocols failed", list resets
        ├─ device has no internet            → "no internet" alert
        └─ popup + 10 s countdown → connect with next protocol (trigger: failover)
              user can: pick a protocol now │ cancel (disconnects)
```

Rules:

- **Only one extra attempt** per connect. Retries reuse the same attempt id.
- A server that failed by timeout or failed test is skipped for the rest of this location and
  protocol.
- Starting a connect yourself stops a running countdown (VPN-77).

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| VPN-33 | Manual mode | Any protocol failure | "Switch to Auto?": Switch → Auto and reconnect; Cancel → disconnect | D |
| VPN-34 | Auto, no preferred protocol | Failure after the retry | Popup with a 10 s countdown; pick one now, wait, or Cancel (disconnects) | D |
| VPN-88 | Failover connect succeeded, network has no matching preferred protocol | Connected | "Set as Preferred" screen; accepting saves it for this network | D |
| VPN-89 | Every failure path | — | Exactly one retry before failover; never two | U |

---

## 12. Network situations

| ID | Situation | Behaviour | Run |
| --- | --- | --- | --- |
| VPN-90 | Wi-Fi, auto-secure on (secured) | Normal connect; the OS keeps the VPN up on it | D |
| VPN-91 | Wi-Fi, auto-secure off (trusted) | A user connect is **one-time**: the network stays out of the auto-connect rules until it connects or the user disconnects. Joining it later, the OS drops the VPN | D |
| VPN-92 | Cellular | One entry, "Cellular", secured or trusted like Wi-Fi (matched by interface type) | D |
| VPN-93 | Offline | Connect → "No internet" alert; Home shows the no-internet icon | S |
| VPN-94 | Local address outside the private ranges | Kill switch forced on, LAN not excluded (§6) | D |
| VPN-95 | Internet works, API blocked | No tunnel up → preparing fails → protocol switch. A tunnel up → drop it, retry once (VPN-36). Logged out → emergency connect (VPN-67) | D |
| VPN-96 | Network has a preferred protocol | Connects with it first; failure shows no popup | D |
| VPN-97 | Wi-Fi ↔ cellular while connected | The OS moves the tunnel; failover history wiped, last-good protocol forgotten; reconnect only if the new network's preferred protocol differs | D |
| VPN-98 | Never-seen Wi-Fi | Saved secured, or trusted when "Auto-Secure New Networks" is off; rules rebuilt | D |
| VPN-99 | Captive portal, IPv6-only network | No specific handling: the connect or its test fails and §11 applies ⚠ | D |

The Wi-Fi name needs location permission; without it the network is "Unknown" and per-network
rules can't apply. tvOS never has a Wi-Fi name.

---

## 13. Account situations

| ID | Account | Behaviour | Run |
| --- | --- | --- | --- |
| VPN-100 | Banned (`status 3`) | Connect blocked with the Banned popup, static IP included; a session update disables the VPN | U |
| VPN-101 | Out of data (`status 2`) | Connect blocked with the out-of-data popup, except static IP and custom config; while connected, disconnects unless a custom config | N |
| VPN-102 | Free, Pro location | Upgrade prompt, no tunnel | S |
| VPN-103 | Free with a purchased location | That Pro location connects | N |
| VPN-104 | Pro → Free while connected | On a Pro location: disconnect. Credentials renewed, WireGuard keys deleted. A health check in the gap before shared storage updates can drop the tunnel | D |
| VPN-105 | Free → Pro | Credentials renewed, keys deleted; next WireGuard connect re-registers | D |
| VPN-106 | Any status change | WireGuard keys deleted | U |
| VPN-107 | Session invalid | Logout, from a connect error, the tunnel's report, or a refresh | U, D |
| VPN-108 | Ghost account | Same as Free or Pro | D |
| VPN-109 | Not logged in | Only emergency connect; Shortcuts reply "something went wrong" | S |

---

## 14. While connected

| ID | Event | Behaviour | User gets | Run |
| --- | --- | --- | --- | --- |
| VPN-46 | Network changes | Reconnect only if the new network's preferred protocol differs | A short reconnect, or nothing | D |
| VPN-47 | Join a network with auto-secure off | Disconnect (the app in the foreground, or the OS rule) | Disconnected | D |
| VPN-48 | Mark the current network trusted | Disconnect now; rules rebuilt | Disconnected | D |
| see VPN-19 | Server drained | Reconnect in the same location; disconnect after a downgrade on a Pro location | A short reconnect | D |
| VPN-49 | Push `user_expired` | Disconnect, session refresh | Disconnected | D |
| VPN-50 | Out of data / banned | Disconnect (custom configs kept on out of data) | Disconnected | N, D |
| VPN-51 | The tunnel detects an invalid session or a Free↔Pro change | It **records** the reason (doesn't stop); on the next disconnect or foreground the app logs out, or resets profiles and refreshes | Logout, or a reset | D |
| VPN-111 | **App comes to the foreground** | `test()`: fetch the IP through the tunnel. Cold launch: wait up to 5 s for the state first | — | D |
| VPN-112 | …and the tunnel is dead | Mark the server failed (not hydra), validate the location. Valid → stop the dead tunnel, reconnect same protocol on another server. Invalid → disconnect | Repaired, or Disconnected | D |
| VPN-113 | …the test fails after the user disconnected or changed location | Nothing (#1248) | — | D |
| VPN-114 | …the tunnel is down but kill switch is still on | Turn kill switch off so the device has internet | Disconnected, internet works | D |
| VPN-115 | App goes to the background during the test | Test cancelled; next foreground tests again (#1238) | — | D |
| VPN-116 | Device wakes / WireGuard handshake retries / OpenVPN reconnects | The tunnel checks the session (at most every 10 s; on wake at most every 10 min) | — | D |
| VPN-117 | Foreground, app thinks it's offline after a 0.5 s recheck | Disconnect, "No internet" alert | Disconnected | D |

---

## 15. When the app isn't running

- **Every connect started from the app turns auto-connect on.** The OS keeps the VPN up, and restarts
  it, on every network except those with auto-secure off.
- **Disconnect** turns auto-connect and kill switch off, so the OS doesn't reconnect.
- When the OS restarts a tunnel, the app isn't involved. The tunnel rebuilds itself from the last
  saved server and keys, with the hydra front if needed. Nothing tests internet until the app comes
  to the foreground.

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| VPN-53 | Connected from the app | Kill the app | The tunnel keeps running. Reopen → Connected on Home, then `test()` (VPN-111) | D |
| VPN-54 | Connected once from the app | Leave the network and come back, or switch networks | The OS reconnects on every network except trusted ones | D |
| VPN-55 | Connected | Reboot | The OS restarts the tunnel from the last saved server and keys; no test until the app opens | D |
| VPN-56 | One-time connect on a trusted network | — | That network stays out of the rules until it connects or the user disconnects | D |
| VPN-57 | User disconnected | Network changes, reboot | Nothing reconnects | D |
| VPN-58 | Connected | App update installed | The tunnel stops; the next launch resets profiles: Disconnected, auto-connect off | D |
| VPN-59 | Connected, tunnel dead | Kill and relaunch the app | Waits for the state, tests, repairs (#1249) | D |
| VPN-118 | Shortcut "Connect", disconnected | Run it | Starts the last saved profile, waits ~10.5 s, replies. The app learns of it only through the status change: no sounds, counters, failover or test | D |
| VPN-119 | Shortcut "Disconnect", connected | Run it | Auto-connect off, tunnel stopped, waits ~5.5 s, replies | D |
| VPN-110 | Logout while connected | — | Tunnel stops; Settings › VPN shows no Windscribe profiles | D |

---

## 16. Logging: knowing what went wrong (or right)

Logs stay on the device, and users share them only when they choose to. A shared log must answer
these questions without a reproduction:

1. **What was asked?** Trigger, target, protocol and port, and the settings.
2. **What did the box decide, and why?** Why this protocol, this server, a retry, a failover.
3. **How far did it get?** Which stage, and how long each stage took.
4. **What was the outcome?** Success, or the failure reason with its evidence.
5. **What did the user see?** Which prompt or alert, or which state.
6. **What happened outside the app?** OS restarts, health checks in the tunnel, status changes.

### Rules

- **One attempt id per connect intent.** Every app line, every retry and every extension line for
  that connect carries `attempt_id=…`.
- **One line per stage, with `result=`**, as `key=value` pairs so lines can be grepped and compared.
- **Log the decision with its reason**: `reason=forced_refresh`, `excluded_failed=2`,
  `failover next=IKEv2`.
- **Classify the failure and keep the evidence:** the reason plus the raw system or extension error
  (domain/code). **Read the evidence before tearing the tunnel down**, because teardown erases it.
- **Log what the user was shown.**
- **Release builds keep only info and above.** Anything needed for a field report must not be debug.
- **Never log secrets:** keys, credentials, auth hashes, full configs. Redact IPs and usernames. A
  hydra entry is shown in full in the alert but redacted in logs.
- Tunnel extensions **flush immediately**; the OS can kill them right after a line.

### Attempt trace: what exists today

| Stage | Example | Status |
| --- | --- | --- |
| attempt.start | `attempt_id=… stage=attempt.start protocol=WireGuard connection_type=user` | ✅ (location on a separate `VPNConfiguration` "Attempting connection" line) |
| WireGuard registration decision | `stage=wg_init.decision result=refresh reason=first_endpoint_for_repository` | ✅ |
| Tunnel address | `stage=local_ip.generated family=ipv4 result=success` | ✅ |
| Config saved | `stage=config.persisted result=success` | ✅ |
| Config built | `stage=config.built result=success protocol=…` | ✅ |
| Tunnel start | `stage=tunnel.start protocol=…` + "Starting manager: … tracked=…" | ✅ |
| Extension start | `stage=provider.start origin=app\|system` | ✅ WireGuard only |
| Extension ready / failure | `stage=provider.ready` / `stage=provider.failure reason=dns_resolution` | ✅ WireGuard only |
| Tunnel connected | `stage=tunnel.connected result=success` | ✅ |
| Classified failure | `VPNFailure attempt_id=… protocol=… stage=timeout reason=timedOut provider=none system_domain=… system_code=…` | ✅ classified failures only |
| attempt.end | `stage=attempt.end result=success\|failure\|cancelled error_type=…` | ✅ (`error_type` is only the type name) |

Supporting lines: status changes (`VPNConfiguration` "Status notification: manager=… status=…
tracked=…"), the protocol list (`ProtocolManager` "Protocols to connect List: …"), server choice
("returns pinned node / calculated node", "Excluded N failed servers", "Added failed node"), retries
("Retrying WireGuard once…", "Trying with next node", "Configuration is invalid"), failover ("X failed
to connect", "Countdown completed – auto selecting", "No more protocol left"), the foreground test
(`LifecycleManager` "testing connectivity", "Connected to VPN but no internet", "Location is valid
connecting…"), the tunnel health check ("Control plane requested tunnel stop for reason: N"), and the
OpenVPN proxy ("Starting local proxy: type=…").

`NEVPNStatus` values: 0 invalid, 1 disconnected, 2 connecting, 3 connected, 4 reasserting,
5 disconnecting.

### Reading a log for one failed connect

1. Find `stage=attempt.start` near the reported time; take its `attempt_id`.
2. Grep that id: app stages, WireGuard extension stages and any `VPNFailure` line.
3. The last stage with `result=success` is how far it got.
4. `VPNFailure` gives the reason and raw evidence; without it, look at `attempt.end error_type`.
5. Then "Protocols to connect List" or "failed to connect" shows what failover did.
6. "It connected by itself": look for `origin=system` and status notifications without an
   `attempt.start`.

### Logging rows

| ID | Given | Then | Run |
| --- | --- | --- | --- |
| VPN-120 | Any user connect, including its retry | One `attempt_id` from `attempt.start` to `attempt.end`, also on WireGuard extension lines | D |
| VPN-121 | A classified failure | A `VPNFailure` line with reason and system domain/code, written before teardown | D |
| VPN-122 | An exported log from any run | No keys, auth hashes, credentials, full configs or unredacted IPs (redaction scan) | D |
| VPN-123 | A release build | Every line needed for the trace above is at info or higher | D |

### What's missing (add when touching this area)

- The OpenVPN/IKEv2 extensions have no attempt id or stage lines.
- Failures that aren't classified end with only `error_type=VPNConfigurationErrors`.
- Retries aren't numbered (no `try=`).
- The user outcome isn't logged.
- No duration per stage.
- The test step's progress lines are debug only, so release logs don't have them.
- The foreground repair has no `attempt.start trigger=foreground_test`, so it looks like an
  unexplained connect.
- Shortcuts / widget connects log under `AppIntents` with no attempt id or protocol.

---

## 17. Known gaps and open questions

Found in the current source; none confirmed as intended or as a bug.

- **A health-check failure inside the tunnel doesn't stop the tunnel.** It only records the reason;
  the app acts at the next disconnect or foreground (VPN-51).
- **The "auth failure → refresh credentials and retry" path never runs.** Nothing produces that
  failure.
- **The foreground repair skips the normal connect.** No Connecting state, no extra retry, no
  protocol switch; a failure is only logged (VPN-112).
- **Shortcuts / widget / URL connects can't recover** and skip the account checks (VPN-22, VPN-118).
- **The status label reads the saved profile**, not the running tunnel (#1216).
- **"Connecting" alert while disconnecting** in the All list (VPN-74).
- **Captive portals and IPv6-only networks** have no specific handling (VPN-99).
- **The test step logs at debug only**, so release logs can't show it (§8 step 7).
- Dead code to ignore: `TunnelApiManager` is unused; `needsReconnect` is never read;
  `ProtocolManager.onConnectStateChange` has no caller.

---

## 18. Testing it

### Fixtures

**Accounts** (macOS Keychain by label, `scripts/test-account.sh`; never in the repo): `free-prod`,
`pro-prod`. Still to create: `out-of-data-prod`, `wg-key-limit-prod`, `static-ip-prod`, `alc-prod`
(Free with a purchased location), and an account whose session can be invalidated by "log out of all
devices". Banned and expired: **U** with a seeded session.

**Devices:** an iPhone on the latest iOS, one on the lowest supported iOS, an Apple TV for tvOS rows.
Always ask the owner before a device run.

**Networks:** normal Wi-Fi; cellular; airplane mode; two Wi-Fi networks (one with a preferred
protocol); a Wi-Fi with a non-private address (or a router set up that way); the test router below.

**Other:** a custom `.ovpn` (with and without `auth-user-pass`) and a `.conf`; a hydra profile with a
reachable and an unreachable entry; a static IP on `static-ip-prod`.

**Cheap hooks:** Preferences → Help → Advanced Parameters: `ws-force-node=<hostname>` pins the
server (VPN-85), so a router rule can target one known IP.

### Router recipes

A GL.iNet test router (OpenWrt, `nft`) between the device and the internet. The device joins its
Wi-Fi; the Mac reaches it over its LAN. Rules go in their own table so removing the table undoes
them; a reboot clears everything.

| Recipe | Forces | How |
| --- | --- | --- |
| **Dead tunnel** | A tunnel that looks connected but carries nothing (VPN-112, VPN-59) | Connect; find the server IP from `conntrack -L -s <device-ip>` (the flow whose bytes keep growing). In table `inet ws_test`, a chain hooked at `prerouting` priority `-300` (raw) with `ip daddr <server> drop` and `ip saddr <server> drop`, then `conntrack -D -d <server>` and `-s <server>`. The conntrack delete matters: the router's fast path otherwise keeps forwarding the existing flow. Undo: `nft delete table inet ws_test` |
| **API unreachable** | API calls fail while internet works (VPN-36, VPN-95, emergency connect) | In table `inet ws_api`, a forward chain rejecting the device's TCP 80/443 **except** to the server's subnet, `with tcp reset`. Arm it only while connected, or background traffic trips it early. A watcher can lift it N s after the first hit |
| **Per protocol** | One protocol fails, so retry and failover run (VPN-31, VPN-34, VPN-35) | See below |

#### Failing exactly one protocol

Ports overlap between protocols (443 is in almost every list, and WStunnel seems to have only 443), so
blocking a port can fail more than one protocol. Two approaches, in order of preference:

1. **A port only that protocol uses.** Read each protocol's port list from the port map (Preferences
   → Connection → Manual → Protocol → Port shows it; the debug log has the fetched map). Pick, per
   protocol, a port no other protocol lists. In the test, set Manual mode with that protocol and
   port (or make it the network's preferred protocol, for failover runs), force the server with
   `ws-force-node`, and block that transport and port toward the server: in table `inet ws_test`, a
   chain hooked at `forward` (don't name it `fwd`, that's an nft keyword) with
   `ip saddr <device> ip daddr <server> udp dport <port> drop` (or `tcp dport`). Only that protocol
   fails; the others connect on their own ports.
2. **Where no unique port exists** (WStunnel, and any protocol whose list is all shared ports):
   block by transport, port and server, and accept that every protocol on that combination fails
   with it. TCP 443 to the server fails TCP, Stealth and WStunnel together, so check WStunnel's own
   failure by keeping the other two on their unique ports. Make sure the API isn't on the blocked
   path (block only toward the forced server's IP).

IKEv2 is the easy case: UDP 500 and 4500 belong to it alone.

**To do on the router:** build the table of ports per protocol from the live port map, mark which
ports are unique, and turn the two approaches into a script per protocol. Until that's done, rows
needing exactly one protocol to fail use approach 2.

| Protocol | Unique-port approach possible? |
| --- | --- |
| WireGuard | Expected yes (to confirm from the port map) |
| IKEv2 | Yes: UDP 500 / 4500 |
| UDP | To confirm from the port map |
| TCP | To confirm from the port map |
| Stealth | To confirm from the port map |
| WStunnel | Probably not: 443 only, shared with TCP and Stealth |

### How to force each outcome

| Outcome | How |
| --- | --- |
| Prompt: upgrade | `free-prod`, a Pro location |
| Prompt: privacy | Fresh install, connect before accepting |
| Prompt: credentials | `.ovpn` with `auth-user-pass`, credentials not saved |
| Prompt: key limit | `wg-key-limit-prod`, WireGuard |
| Alert: no internet | Airplane mode |
| Alert: hydra | Hydra profile with an unreachable entry |
| Protocol switch | Per-protocol router block, Auto |
| Switch to Auto | Per-protocol block, Manual |
| All protocols failed | Block everything to the forced server |
| Logout | Invalidate the session from another device, then wake or foreground |
| Silent | Decline the key-limit prompt |
| Foreground repair | Dead-tunnel recipe, background → foreground |

### Evidence per device run

A screen recording, the exported log (Preferences → Help → Send/View debug log), the attempt ids
involved, and for router runs the rule and its counters. Report results per ID in the format of
[`testing/TEST_PLAN_TEMPLATE.md`](testing/TEST_PLAN_TEMPLATE.md).

### Smoke set (run first, and after any connection change)

| # | Rows | What |
| --- | --- | --- |
| 1 | VPN-27 | Connect and disconnect on each of the six protocols, `pro-prod` |
| 2 | VPN-28, VPN-57 | Disconnect stays disconnected across a network change |
| 3 | VPN-76, VPN-30 | Change location while connected; one attempt id |
| 4 | VPN-34, VPN-17, VPN-88 | Block WireGuard → retry, countdown, next protocol, "Set as preferred" |
| 5 | VPN-112 | Dead tunnel → foreground repair |
| 6 | VPN-53, VPN-59 | Kill the app while connected, and with a dead tunnel; relaunch |
| 7 | VPN-42, VPN-102 | Offline alert; Free user on a Pro location |
| 8 | VPN-91, VPN-48 | Trusted Wi-Fi: one-time connect; marking trusted disconnects |
| 9 | VPN-64, VPN-66 | Custom `.ovpn` and `.conf` |
| 10 | VPN-118, VPN-119 | Shortcut connect and disconnect |

### Identifiers a UI harness needs

The iOS app has no accessibility identifiers yet. For the connection: `home.connect`, `home.status`,
`home.protocol`, `home.port`, `home.protocolRow`, `home.ip`, `home.locationName` (see the
[Home section](functional-spec/03-home.md) for the lists), plus `protocolSwitch.row.<protocol>`,
`protocolSwitch.countdown`, `protocolSwitch.cancel`, `protocolResult.setPreferred`,
`protocolResult.switchToAuto`, `protocolResult.sendLog`, `protocolResult.cancel`, `privacy.accept`,
`credentials.submit`.

### Unit-testable seams

The policy behind most rows can be tested without a device: protocol order (`ProtocolManager`,
`ProtocolPlanner` on `neo-5.0`), server selection with a seeded random, failure classification
(`VPNFailureClassifier`), retry and failover decisions, on-demand rules from the network list,
kill switch / LAN → profile settings (`VPNUserSettings`), OpenVPN config patching, hydra decisions,
access checks, and parsing the status label from a saved profile. Existing suites:
`LifecycleManagerTests`, `ConnectionViewModel` and `ProtocolManager` tests in `WindscribeTests`.

The connection engine plans reuse this document: [`VPN_CONNECTION_ENGINE_PLAN.md`](VPN_CONNECTION_ENGINE_PLAN.md)
and its parity test plan [`VPN_CONNECTION_ENGINE_TEST_PLAN.md`](VPN_CONNECTION_ENGINE_TEST_PLAN.md),
whose device scenarios D1–D25 cover these rows on both engines.

---

## Appendix: where the behaviour lives

| Behaviour | Code |
| --- | --- |
| Connect/disconnect commands, UI state, failure → user outcome | `Windscribe/ViewControllers/MainViewController/Models/ConnectionViewModel.swift` |
| Checks, retry policy, auto-connect rules, state from the OS | `Windscribe/Managers/VPN/VPNManager*.swift` |
| One attempt: prepare, switch profiles, start, wait, test | `Windscribe/Managers/VPN/Utils/ConfigurationsManager+Connect.swift` |
| Preparing configs, server choice, hydra | `Windscribe/Managers/VPN/Utils/ConfigurationsManager+config.swift`, `+Hydra.swift` |
| Kill switch, LAN, DNS → profile | `Windscribe/Managers/VPN/Utils/VPNUserSettings.swift` |
| Status label from the saved profile | `Windscribe/Managers/VPN/Utils/ConfigurationsManager+Info.swift` |
| Failure reasons and classification | `Windscribe/Managers/VPN/Utils/VPNConfigurationErrors.swift` |
| Protocol order and failover countdown | `Windscribe/Managers/Protocols/ProtocolManager.swift` |
| Protocol popups | `Windscribe/Modules/Popup/Connection/` |
| Networks and auto-secure | `Windscribe/Repository/WifiNetwork/`, `Windscribe/Managers/Wifi/WifiManager.swift` |
| Foreground test, launch recovery | `Windscribe/Managers/Lifecycle/LifecycleManager.swift` |
| Tunnels and in-tunnel health check | `WireGuardTunnel/`, `PacketTunnel/`, `Windscribe/Managers/VPN/ControlPlane.swift` |
| Shortcuts / widget | `AppIntents/Intents/Connect.swift`, `Disconnect.swift`, `HomeWidget/HomeWidget.swift` |
