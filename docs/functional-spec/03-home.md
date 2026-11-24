# 03 · Home

The main screen: connection state, the location lists and everything around them. What the
connection itself does is in [VPN_CONNECTION.md](../VPN_CONNECTION.md); this section is what the user sees and can
tap.

Most of it runs on the **simulator** (lists, search, favourites, custom config import, popups,
layout). Anything that needs a real tunnel, the Wi-Fi name or haptics needs a **device**.

## Layout

Top to bottom:

1. **Header:** flag background, menu button (→ Preferences), logo, PRO badge, green unread dot.
2. **Status row:** status pill, circumvent-censorship icon, protocol, port, preferred-protocol dot,
   "›" arrow.
3. **Location name:** city (bold) and nickname; wraps to two lines.
4. **Network row:** network card (left), IP view (right).
5. **Connect button** (top right).
6. **Tabs:** All, Favourites, Static IP, Custom Config, and Search.
7. **Lists:** four pages, swiped horizontally.
8. **Free footer** (free users only).

iPhone is portrait only; iPad rotates and re-pages to the selected tab. Smaller and notched iPhones
use different sizes.

## Connection state on screen

| ID | State | Status pill | Connect button | Background | Run |
| --- | --- | --- | --- | --- | --- |
| HOME-01 | Disconnected / invalid | "OFF", white; protocol and port white; no "›" | No ring, "off" centre | Midnight; "disconnected" flag effect | S |
| HOME-02 | Connecting | Animated dots, connecting sound | Spinning ring | Connecting blue | D |
| HOME-03 | Testing (tunnel up, checking internet) | Dots | Static connected ring | Connected colour | D |
| HOME-04 | Connected | "ON", green; protocol and port green; "›" unless a custom config | Static green ring | Connected blue; "connected" flag effect. Connect sound only after connecting or testing, not when launching into Connected | D |
| HOME-06 | Disconnecting | "OFF" | No ring | Black | D |
| HOME-07 | Offline, not connecting | A no-internet icon instead of text | — | — | S |
| HOME-08 | Before any VPN info exists | Protocol and port show the next protocol to be tried | — | — | S |
| HOME-09 | Current Wi-Fi has preferred protocol on, and it matches the label | Preferred dot shown | — | — | D |
| HOME-10 | Circumvent censorship on | Circumvent icon shown | — | — | S |

## Connect button

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| HOME-11 | Search open | — | The connect button is disabled | S |
| HOME-12 | Disconnected, banned | Tap connect | Banned popup, no connect | U |
| HOME-13 | Disconnected, out of data, target not a static IP | Tap connect | Out-of-data popup | N |
| HOME-14 | Disconnected, Pro location, the account just went Pro → Free | Tap connect | Pro-expired popup | U |
| HOME-15 | Disconnected, offline | Tap connect | "No internet" alert | S |
| HOME-16 | Disconnected, custom config selected | Tap connect | The account checks above are skipped | D |
| HOME-17 | Disconnected, eligible | Tap connect | Medium haptic; connect ([VPN_CONNECTION.md](../VPN_CONNECTION.md)) | D |
| HOME-18 | Any other state, **including Connecting** | Tap connect | Disconnect; a connect in progress is cancelled | D |
| HOME-19 | Current Wi-Fi is trusted (auto-secure off) | Tap connect | One-time connect: this network is left out of the auto-connect rules until it connects or the user disconnects | D |
| HOME-20 | Privacy not accepted | Tap connect | Privacy popup; accepting connects | S |
| HOME-21 | Connected for the 2nd / 5th / every 3rd time | Connect succeeds | Push primer / Siri shortcut sheet / rate-us check ([06](06-news-and-popups.md)) | D |
| HOME-22 | Connected, not a custom config | Tap the status row | Protocol switch screen (change mode) | D |

## Account-driven UI

| ID | Given | Then | Run |
| --- | --- | --- | --- |
| HOME-05 ⚠ | Pro | PRO badge from `isPremium`. Unlimited-plan users (`-9`) get Pro access but no badge | U |
| HOME-23 | Free | Footer with a data-left circle ("X.XX GB"), coloured by percentage; at 0 % the header reads out of data. Tapping it opens Upgrade. Lists get a 50 pt bottom inset | S |
| HOME-24 | Pro or unlimited | No footer | S |
| HOME-25 | Banned / out of data / Pro expired | The popups in [01](01-launch-and-session.md) SES-08–SES-10 | U |

## Location name and flag

| ID | Selected target | Name line | Second line | Run |
| --- | --- | --- | --- | --- |
| HOME-26 | Server location that is the best location | "Best Location" | Nickname | S |
| HOME-27 | Server location | City | Nickname | S |
| HOME-28 | Custom config | "Custom Config" | Config name (never the emergency config) | S |
| HOME-29 | Static IP | City | The static IP | N |
| HOME-30 | Target no longer exists | Blank | Blank | U |

The selection is saved in app-group `savedLastLocation` as `<datacenterId>`, `static_<id>` or
`custom_<uuid>`. While connected, a "Best Location" name isn't refreshed.

## Tabs and search

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| SRCH-01 | Any tab | Swipe or tap a tab icon | The page and highlighted icon change; medium haptic at the end of a drag | S |
| SRCH-02 | Any tab | Tap Search | Switches to All, hides the tab icons, collapses all countries, hides Best Location, removes pull-to-refresh, disables connect and paging, focuses the field | S |
| SRCH-03 | Searching | Type | Case-insensitive. Order: country starts with, city/nickname starts with, country contains, city/nickname contains. A country match shows all its cities; a city match only the matching ones; matches expand. Header "All Servers (N)", N = countries (cities when not searching) | S |
| SRCH-04 | Searching | Tap X | Clears the text | S |
| SRCH-05 | Searching | Tap exit | Closes search, back to the previous tab | S |
| SRCH-06 | Searching | Tap a result | Closes search, then acts as LOC-08 | S |
| SRCH-07 | Searching | Leave Home and return | Search is closed | S |

## All locations

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| LOC-01 | Server list loaded | Open All | Header "All Servers (cities)". Row 0 "Best Location" (when known). Countries collapsed | S |
| LOC-02 | Free user | — | Pro-only countries show a star unless the account bought that location | S |
| LOC-03 | Country | Tap | Expands / collapses; icon changes, name brightens | S |
| LOC-04 | City | — | City + nickname. Icon: Pro (locked), 10G (10 Gbps link), else a pin. P2P-not-allowed icon. "Down" pylon when unavailable. Signal bars ≤100 ms / ≤250 / &gt;250 and "NNms"; hidden when unknown. Load circle when Location Load is on | S |
| LOC-05 | Sort = Geography (default) / Alphabet / Latency | Change in Preferences | Server order / country name / best city latency, unknown last. All countries collapse | S |
| LOC-06 | Offline | Tap a city | Nothing | S |
| LOC-07 | City in maintenance | Tap | Maintenance popup ("Check Location Status" → status page, Back) | N |
| LOC-08 | Pro city, no access | Tap | Upgrade screen | S |
| LOC-09 | Idle (not connecting or disconnecting) | Tap a city | Saved as the target and **connects even when disconnected**; reconnects when connected | D |
| LOC-10 | Idle | Tap Best Location | Saved as target and best location, connects | D |
| LOC-11 | Connecting | Tap a city or Best Location | "Connecting" alert | D |
| LOC-12 ⚠ | Disconnecting | Tap a city | "Connecting" alert (the other tabs say "Disconnecting") | D |
| LOC-13 | City | Tap an empty heart | Favourite saved at once | S |
| LOC-14 | City | Tap a full heart | "Remove favourite?" Cancel / Remove | S |
| LOC-15 | API fails | Server list refresh | Silent: the cached list stays. An empty list shows only Best Location and "All Servers (0)" | U |
| LOC-16 | Disconnected | Pull to refresh | "Refresh latency": static IPs refetched, static IPs pinged, all servers pinged (skipped if a run is going), custom configs pinged. **The server list is not refetched** | S |
| LOC-17 | Connected or connecting | Pull to refresh | The spinner ends at once; no pings while connected | D |

## Favourites

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| FAV-01 | No favourites | Open | Empty view "no favourites", no button, no pull-to-refresh | S |
| FAV-02 | Favourites | Open | Flag, "City Nick", pinned IP or "Random IP", latency, full heart. A favourite whose location is gone is hidden silently | S |
| FAV-03 | Sort = Geography or Alphabet | — | By city, then nickname | S |
| FAV-04 ⚠ | Sort = Latency | — | Ascending, but **unknown first** (the All list puts it last) | U |
| FAV-05 | Favourite | Tap row | As LOC-06…LOC-09; "Disconnecting" alert while disconnecting | S, D |
| FAV-06 | Favourite | Tap heart | Remove confirmation. No swipe actions | S |

## Static IPs

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| SIP-01 | No static IPs (any account) | Open | "No Static IPs" and "Add Static IP" → the static IP page in an in-app Safari sheet | S |
| SIP-02 | `static-ip-prod` | Open | City, IP and latency per row; footer with the device name and "Add Static IP" | N |
| SIP-03 | Static IP inactive | Tap | Maintenance popup | N |
| SIP-04 | Idle | Tap | Saved as `static_<id>`, connects with its own credentials, never through a hydra front | D |
| SIP-05 | Out of data | Tap | Still connects | N, D |

## Custom configs

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| CC-01 | No configs | Open | Empty view with "Add" | S |
| CC-02 | Config tab | Add → pick `.ovpn` / `.conf` (several allowed) | Imported, listed with name and latency. Other file types are ignored silently | S |
| CC-03 | Config tab | Import a file with an existing name | "Error" alert about the same file name | S |
| CC-04 | Config tab | Import a file with no remote / Endpoint, a `fragment` line, or bad encoding | "Error" alert with the reason | S |
| CC-05 | OpenVPN file | Import | `route` lines removed; UDP if no protocol; first port-map port if no port; bundled cert added if missing; credentials needed if it has `auth-user-pass` | U |
| CC-06 | Logged in | Share or "Open in" a config file | Imported, Home switches to the Config tab. Logged out: ignored | S |
| CC-07 | Config | Swipe left | Delete (with confirmation: file, record, credentials removed); Edit when credentials are needed (credentials popup) | S |
| CC-08 | Config needs credentials, none saved | Tap | Credentials popup; the config becomes the target only after submit, then connects | S, D |
| CC-09 ⚠ | The selected config | Delete it | The selection is **not** reset (it compares `custom_<uuid>` with the bare uuid); the location name goes blank | U |
| CC-10 | Config selected | — | No "›"; account checks skipped; out of data doesn't disconnect; connects with the file's protocol and server, no server retry, no IP pinning | D |

There's no import from a web URL.

## IP view

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| IPV-01 | Any | — | Local IP when disconnected, VPN IP when connected, at most 15 characters; `---.---.---.---` when empty. Changes roll like a slot machine | S, D |
| IPV-02 | IP shown | Single tap | Copied, "Copied" for 1 s. Ignored when the text has "-" | S |
| IPV-03 ⚠ | IP shown | Double tap | Blur on/off, saved in `blur-static-ip-address`, which blurs every IP | S |
| IPV-04 | Connected to a server location the user can access | Open the IP menu | Heart, Rotate, Close. Disabled (50 %) otherwise: disconnected, static IP, custom config, free user on a free location | D |
| IPV-05 | IP menu | Heart, not pinned | Pins this IP: saved as a favourite with the pinned IP; the Favourites icon pulses. Failure → "Could not pin IP" popup | D |
| IPV-06 | IP menu | Heart, already pinned | Removes the favourite, no confirmation | D |
| IPV-07 | IP menu | Rotate | New IP, then the IP is fetched again; fails if it didn't change → "Could not rotate IP". 2 s cooldown | D |

## Network card

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| NET-01 | No location permission | — | "Unknown Network", no arrow. Tap → location permission request | S |
| NET-02 | Permission, Wi-Fi or cellular | — | The network name; insecure icon when auto-secure is off for it. Not updated while connecting | D |
| NET-03 | Known network | Tap or tap the arrow | Network Settings for this network ([05](05-preferences.md) PREF-40…) | D |
| NET-04 | Known network | Double tap | Name blur on/off, saved in `blur-network-name` | D |
| NET-05 | New Wi-Fi joined | — | Saved automatically, secured or not according to "Auto-Secure New Networks"; auto-connect rules rebuilt | D |

## Gestures and other

| ID | Given | When | Then | Run |
| --- | --- | --- | --- | --- |
| HOME-31 | Home | Shake 3 times within 10 s | Shake for Data ([06](06-news-and-popups.md)) | S |
| HOME-32 | Home | Tap the logo, PRO badge, unread dot or the area around them | News Feed | S |
| HOME-33 | Home | Tap the menu button | Preferences | S |
| HOME-34 | Home appears, connected, no network after 0.5 s | — | Silent disconnect | D |
| HOME-35 | Network changes (foreground) | — | Internet check, local IP refresh when disconnected, Wi-Fi saved, network name refreshed | D |
| HOME-36 | VPN goes from connected to disconnected | — | Local IP refresh, protocol list reset, all locations re-pinged | D |

There are no long-press gestures on Home.

## Identifiers this harness needs

Header: `home.menu`, `home.logo`, `home.proBadge`, `home.unreadCount`, `home.newsTapArea`.
Connection: `home.connect`, `home.status`, `home.protocol`, `home.port`, `home.preferredDot`,
`home.circumventIcon`, `home.protocolRow`, `home.locationName`, `home.locationNickname`.
Network row: `home.networkName`, `home.networkArrow`, `home.ip`, `home.ipMenu`, `home.ipMenu.favourite`,
`home.ipMenu.rotate`, `home.ipMenu.close`. Tabs: `home.tab.all`, `home.tab.favourites`,
`home.tab.staticIP`, `home.tab.customConfig`, `home.tab.search`, `search.field`, `search.clear`,
`search.exit`. Lists: `locations.list`, `locations.header`, `locations.best`,
`locations.country.<countryCode>`, `locations.city.<datacenterId>` and inside it `.favourite`,
`.latency`, `.proIcon`, `.downIcon`, `.p2pIcon`; `favourites.list`, `favourites.row.<id>`,
`favourites.empty`; `staticIP.list`, `staticIP.row.<id>`, `staticIP.empty`, `staticIP.add`;
`customConfig.list`, `customConfig.row.<uuid>`, `customConfig.empty`, `customConfig.add`,
`customConfig.delete`, `customConfig.edit`. Footer: `home.freeFooter`, `home.dataLeft`.

## Where to hook

`Windscribe/ViewControllers/MainViewController/` (compiled files only; eight files there aren't in the
build: `States/MainViewController+Status.swift`, `Models/VPNManagerViewModel.swift` and six
`Delegates/*` files), `Models/ConnectionViewModel.swift`, `LocationList/LocationListViewModel.swift`,
`CustomDataSources/LocationsListTableViewDelegate.swift`,
`Components/{Connection Info,IP View,Wifi Info,Search Locations,Free Account Footer}/`,
`Custom Config Picker/`, `Windscribe/Managers/Locations/LocationsManager.swift`,
`Windscribe/Repository/{Locations and Servers,Latency,CustomConfig,StaticIP,BridgeAPI,WifiNetwork}/`.
Existing tests: `LocationListRepositoryTests`, `LatencyRepositoryTests`, `FavouriteListViewModelTests`,
`BridgeApiRepository` tests.

Dead: `.automaticFailed` state, `showConnectionFailedTrigger`, `setOutOfData()`, the
connect-best-location-after-latency-timeout path.
