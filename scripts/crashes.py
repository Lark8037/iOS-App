#!/usr/bin/env python3
"""Weekly crash triage from Xcode Organizer's local cache.

  ./crashes.py refresh                drive Xcode Organizer so it downloads this week's crashes
  ./crashes.py status                 how fresh the Organizer download is (exit 1 if stale)
  ./crashes.py report                 ranked markdown report, annotated with docs/crashes/TRACKER.md
  ./crashes.py report -o docs/crashes/LATEST.md
  ./crashes.py archive --dry-run      what would be uploaded to the GitLab package registry
  ./crashes.py archive                upload new logs as crash-logs/<ISO week>, prune old weeks

Organizer stores what it downloads under ~/Library/Developer/Xcode/Products:

    <bundle>[ (tvOS)]/Crashes/Points/<signature>.xccrashpoint/Filters/<filter>/
        PointInfo.json          crash point name, source file and line, owning bundle
        DistributionInfo.json   counts per version/build, unique devices, lastRefresh
        Logs/*.crash            raw logs; Logs/LocallySymbolicated/ holds better copies

The signature id is Apple's and stays stable across versions, so it is the key
TRACKER.md uses. Nothing here talks to Apple. `refresh` makes Organizer do the
download by clicking through it with Cua Driver (https://cua.ai/docs/cua-driver);
without it, open Organizer by hand.
Uploads go through `glab api`, so glab must be logged in to the GitLab host
(see docs/crashes/README.md for the Teleport proxy).
"""

import argparse
import datetime as dt
import glob
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import uuid
import zipfile

PRODUCTS = os.path.expanduser("~/Library/Developer/Xcode/Products")
PLATFORMS = {"ios": "com.windscribe", "tvos": "com.windscribe (tvOS)"}
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TRACKER = os.path.join(REPO, "docs", "crashes", "TRACKER.md")

GITLAB_PROJECT = "ws%2Fclient%2Fiosapp"
PACKAGE = "crash-logs"
INDEX_FILE = "index.txt"
STALE_DAYS = 7
# Organizer only refreshes the signatures it shows, so a point's "last 14 days" is
# relative to its own refresh. Older refreshes describe the past, not this week.
CURRENT_DAYS = 14
KEEP_DAYS = 183
# Only the newest App Store releases are worth following: users still on older ones
# have to update, and a fix in a new release won't reach them.
RELEASE_COUNT = 3
# Every App Store release is cut from one of these branches; a version without one
# (3.16.0 in TestFlight, a 3.67.0 dev build) is not a release.
RELEASE_BRANCHES = {
    "ios": re.compile(r"^release-branch-(\d+\.\d+\.\d+)$"),
    "tvos": re.compile(r"^(?:release-tvos|tv-release-branch)-(\d+\.\d+\.\d+)$"),
}

# Statuses that claim the crash is gone from `Fixed in` onwards.
FIXED_STATUSES = {"fixed", "verified"}
ROW = re.compile(r"^\|\s*`([A-Za-z0-9_-]{16,})`\s*\|(.*)\|\s*$")
LOG_DATE = re.compile(r"^(\d{4}-\d{2}-\d{2})_")
LOG_VERSION = re.compile(r"^Version:\s+(\d+(?:\.\d+)+)", re.MULTILINE)


def version_key(version):
    return tuple(int(p) if p.isdigit() else -1 for p in re.split(r"[.]", version))


def build_key(label):
    """Order "3.15.1 (5420)" and "3.15.1" labels; a bare version sorts before its builds."""
    version, _, build = label.partition(" (")
    build = build.rstrip(")")
    return version_key(version), int(build) if build.isdigit() else -1


def parse_time(stamp):
    return dt.datetime.strptime(stamp, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=dt.timezone.utc)


def read_json(path):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def process_name(bundle):
    suffix = bundle[len("com.windscribe"):].lstrip(".")
    return suffix or "App"


def counts_by_version(distribution, period):
    """{"3.14.2 (5342)": 13, ...} for one time period, ignoring Apple's "Other" bucket."""
    for meta in distribution.get("appVersionDistribution", {}).get("appVersionAndBuildMetaDatas", []):
        if meta.get("timePeriod") == period:
            return {
                f"{d['appVersion']} ({d['appBuild']})": d["value"]
                for d in meta.get("appVersionAndBuildDatas", [])
                if not d.get("isOtherOverflowCategory")
            }
    return {}


def unique_devices(distribution, period):
    for meta in distribution.get("timeSeriesDistribution", {}).get("timeDistributionMetaDatas", []):
        if meta.get("timePeriod") == period:
            return meta.get("uniqueDeviceCountForTimePeriod", 0)
    return 0


def local_names(product_dir):
    """Organizer's local symbolication of point names, which beats Apple's when Apple had no dSYM."""
    names = {}
    for path in glob.glob(os.path.join(product_dir, "Crashes", "UserData", "*.json")):
        entries = (read_json(path) or {}).get("identifierToUserData", [])
        # Flat list of alternating key, value objects.
        for key, value in zip(entries[::2], entries[1::2]):
            info = value.get("localSymbolicationInfo") or {}
            if key.get("analyticsPointIdentifier") and info.get("crashPointName"):
                names[key["analyticsPointIdentifier"]] = info
    return names


def load_points(platform):
    product_dir = os.path.join(PRODUCTS, PLATFORMS[platform])
    symbolicated = local_names(product_dir)
    points = []
    for point_dir in sorted(glob.glob(os.path.join(product_dir, "Crashes", "Points", "*.xccrashpoint"))):
        signature = os.path.basename(point_dir)[: -len(".xccrashpoint")]
        info, distribution, refreshed, logs = None, None, None, {}
        for filter_dir in glob.glob(os.path.join(point_dir, "Filters", "*")):
            info = info or read_json(os.path.join(filter_dir, "PointInfo.json"))
            candidate = read_json(os.path.join(filter_dir, "DistributionInfo.json"))
            if candidate and "lastRefresh" in candidate.get("header", {}):
                stamp = parse_time(candidate["header"]["lastRefresh"])
                # Every filter carries the cross-version distribution; the newest one wins.
                if refreshed is None or stamp > refreshed:
                    distribution, refreshed = candidate["body"], stamp
            for path in glob.glob(os.path.join(filter_dir, "Logs", "*.crash")):
                logs.setdefault(os.path.basename(path), path)
            for path in glob.glob(os.path.join(filter_dir, "Logs", "LocallySymbolicated", "*.crash")):
                logs[os.path.basename(path)] = path
        if info is None:
            continue
        name = info.get("analyticsPointName", "?")
        location = info.get("sourceFileName", "")
        line = info.get("sourceFileLineNumber") or 0
        local = symbolicated.get(signature)
        if local and (not location or "???" in name):
            name = local["crashPointName"]
            location, line = local.get("sourceFileName", location), local.get("sourceFileLine", line)
        distribution = distribution or {}
        points.append({
            "signature": signature,
            "platform": platform,
            "process": process_name(info["pointIdentifier"]["selectableAnalyticsPointIdentifier"]["bundleIdentifier"]),
            "name": name,
            "location": f"{os.path.basename(location)}:{line}" if location and line else os.path.basename(location),
            "refreshed": refreshed,
            "last14": counts_by_version(distribution, "last14Days"),
            "last365": counts_by_version(distribution, "last365Days"),
            "devices14": unique_devices(distribution, "last14Days"),
            "devices365": unique_devices(distribution, "last365Days"),
            "logs": logs,
        })
    return points


def load_tracker(path=TRACKER):
    """signature -> {family, status, fixed_in, mr} from the TRACKER.md signature tables."""
    tracked, family = {}, None
    try:
        with open(path) as f:
            lines = f.read().splitlines()
    except OSError:
        return tracked
    for line in lines:
        if line.startswith("### "):
            family = line[4:].strip()
        match = ROW.match(line)
        if match and family:
            # | `signature` | Process | Crash point | Status | Fixed in | MR / notes |
            cells = [c.strip() for c in match.group(2).split("|")]
            cells += [""] * (5 - len(cells))
            tracked[match.group(1)] = {
                "family": family,
                "status": cells[2].strip("`").lower(),
                "fixed_in": cells[3].strip("`"),
                "mr": cells[4],
            }
    return tracked


def releases(platform, count):
    """The newest `count` release versions, from the release branches on origin."""
    result = subprocess.run(["git", "-C", REPO, "ls-remote", "--heads", "origin"], capture_output=True, text=True)
    if result.returncode != 0:
        sys.exit(f"git ls-remote origin failed: {result.stderr.strip()}")
    versions = set()
    for line in result.stdout.splitlines():
        match = RELEASE_BRANCHES[platform].match(line.split("refs/heads/")[-1])
        if match:
            versions.add(match.group(1))
    if not versions:
        sys.exit(f"no {platform} release branches on origin")
    return sorted(versions, key=version_key, reverse=True)[:count]


def in_releases(counts, versions):
    return {label: n for label, n in counts.items() if label.split(" ")[0] in versions}


def classify(point, track, latest, current):
    """Flags that put a signature in 'Needs attention'."""
    flags = []
    if track and track["status"] in FIXED_STATUSES and track["fixed_in"]:
        # "Fixed in" may name a build, so earlier TestFlight builds of that version don't count.
        after_fix = {v: n for v, n in point["last365"].items() if build_key(v) >= build_key(track["fixed_in"])}
        if after_fix:
            flags.append(f"still crashing after fix in {track['fixed_in']}")
    if not current:
        return flags
    if not track and sum(point["scope14"].values()):
        flags.append("untriaged")
    seen = {v.split(" ")[0] for v in point["last365"]}
    if latest and seen == {latest}:
        flags.append(f"new in {latest}")
    return flags


def top_versions(counts, limit=3):
    ranked = sorted(counts.items(), key=lambda kv: version_key(kv[0].split(" ")[0]), reverse=True)
    text = ", ".join(f"{v}: {n}" for v, n in ranked[:limit])
    return text + (", …" if len(ranked) > limit else "")


def cell(text):
    return str(text).replace("|", "\\|").replace("\n", " ")


def render_report(platforms, tracker, count):
    out = io.StringIO()
    now = dt.datetime.now(dt.timezone.utc)
    out.write(f"# Crash report\n\nGenerated {now:%Y-%m-%d %H:%M} UTC by `scripts/crashes.py report`. ")
    out.write(f"Counts come from Xcode Organizer and only cover the last {count} releases; `14d` is the last 14 days.\n")
    for platform in platforms:
        points = load_points(platform)
        if not points:
            continue
        versions = releases(platform, count)
        latest = versions[0]
        for p in points:
            p["scope14"], p["scope365"] = in_releases(p["last14"], versions), in_releases(p["last365"], versions)
        refreshed = max((p["refreshed"] for p in points if p["refreshed"]), default=None)
        age = f"{(now - refreshed).days} days ago" if refreshed else "never"

        def is_current(p):
            return bool(p["refreshed"]) and (refreshed - p["refreshed"]).days <= CURRENT_DAYS

        recent = [p for p in points if is_current(p)]
        in_scope = [p for p in recent if sum(p["scope14"].values())]
        older = [p for p in recent if sum(p["last14"].values()) and not sum(p["scope14"].values())]
        out.write(f"\n## {'iOS' if platform == 'ios' else 'tvOS'}\n\n")
        out.write(f"- Organizer data refreshed: {refreshed:%Y-%m-%d} ({age})\n" if refreshed else "- Organizer data: never refreshed\n")
        out.write(f"- Releases covered: {', '.join(versions)}\n")
        out.write(f"- Crashes in the last 14 days: {sum(sum(p['scope14'].values()) for p in in_scope)} across {len(in_scope)} signatures\n")
        if older:
            out.write(f"- Not covered: {sum(sum(p['last14'].values()) for p in older)} crashes across {len(older)} signatures "
                      f"seen only on versions before {versions[-1]} or on internal builds\n")

        rows = []
        for p in in_scope + [p for p in points if p not in recent]:
            track = tracker.get(p["signature"])
            rows.append((p, track, classify(p, track, latest, is_current(p))))
        rows.sort(key=lambda r: (is_current(r[0]), sum(r[0]["scope14"].values()), sum(r[0]["scope365"].values())), reverse=True)

        header = ("| Signature | Process | Crash point | 14d | By release (last 365d) | Refreshed | Tracker |\n"
                  "|---|---|---|---:|---|---|---|\n")

        def row(p, track, extra=""):
            status = f"{track['family'].split('.')[0]} · {track['status']}" if track else "—"
            name = p["name"] + (f" ({p['location']})" if p["location"] else "")
            refreshed_on = f"{p['refreshed']:%Y-%m-%d}" if p["refreshed"] else "never"
            return (f"| `{p['signature']}` | {p['process']} | {cell(name)} | {sum(p['scope14'].values())} "
                    f"| {cell(top_versions(p['scope365'])) or '—'} | {refreshed_on} | {cell(extra or status)} |\n")

        attention = [r for r in rows if r[2]]
        out.write(f"\n### Needs attention ({len(attention)})\n\n")
        if attention:
            out.write(header)
            for p, track, flags in attention:
                out.write(row(p, track, "; ".join(flags)))
        else:
            out.write("Nothing new, untriaged or regressed.\n")

        external = [r for r in rows if r[1] and r[1]["status"] == "external" and is_current(r[0])]
        active = [r for r in rows if not r[2] and r not in external and is_current(r[0])]
        out.write(f"\n### Tracked, still occurring ({len(active)})\n\n")
        if active:
            out.write(header)
            for p, track, _ in active:
                out.write(row(p, track))
        else:
            out.write("None.\n")

        if external:
            out.write(f"\nExternal (not our code): {sum(sum(r[0]['scope14'].values()) for r in external)} crashes in 14 days "
                      f"across {len(external)} signatures.\n")

        tracked_quiet = [p for p in points if p not in in_scope and tracker.get(p["signature"])
                         and tracker[p["signature"]]["status"] not in ("verified", "external")]
        if tracked_quiet:
            out.write(f"\n### Tracked, quiet or not refreshed ({len(tracked_quiet)})\n\n"
                      f"No crashes in the covered releases for 14 days, or Organizer has not refreshed them. "
                      "Candidates to mark `verified` once the fixed build has enough sessions.\n\n")
            out.write(header)
            for p in tracked_quiet:
                out.write(row(p, tracker[p["signature"]]))
    return out.getvalue()


# Organizer only downloads a signature's counts and logs when it is selected, so
# `refresh` selects every row of the two-week list. It leans on these parts of
# Xcode's UI, which change at most once a year; fix them here when it breaks.
ORGANIZER_WINDOW = "_IDEProductsUI:OrganizerWindow"
PRODUCT_POPUP = "_IDEProductsUI:ProductsPopUpButton"
POINTS_TABLE = "_DVTAnalyticsKit:AnalyticsPointsPageableSourceList"
FILTER_PREFIX = "_DVTProducts:Filters:"
TIME_PERIOD = FILTER_PREFIX + "TimePeriod"
APP_VERSION = FILTER_PREFIX + "AppVersion"
APP_BUILD = FILTER_PREFIX + "AppBuild"
# Product pop-up. Its titles vary: the iOS or tvOS app may show a
# "(iOS App)"/"(tvOS App)" suffix or just the bare name, depending on what is
# selected and on the Xcode session. Only the iOS app has the Destinations
# (Platform) filter, so that filter is what confirms which app is selected.
PLATFORM_FILTER = FILTER_PREFIX + "Platform"
PRODUCT_NAME = "Private VPN Proxy – Windscribe"
PRODUCT_SUFFIX = {"ios": "(iOS App)", "tvos": "(tvOS App)"}
SELECT_TIMEOUT = 10
# Organizer fetches a signature at most once per Xcode session, so a row that
# writes nothing within FIRST_WRITE is already current.
FIRST_WRITE = 6
FRESH_HOURS = 6
DOWNLOAD_TIMEOUT = 30
DOWNLOAD_QUIET = 2

# Shared by every run_script call. The sandbox has no filesystem, so Python
# decides when a download has finished; these only find and press controls.
ORGANIZER_JS = r"""
const app = await cua.getApp({pid: ARGS.pid, windowId: ARGS.window});
// The crash list keeps every page it has loaded, and walking its rows takes seconds
// each once it is long. Every control used here sits at depth 4 or less, so lookups
// stop there; only an open pop-up's menu items are deeper.
async function rows(query, max_depth = 4, timeout_ms = 20000) {
  // The driver stops at 2000 elements by default, which a long list fills before the toolbar.
  const state = await app.getState({query, max_depth, max_elements: 20000, include_screenshot: false, timeout_ms});
  return state.tree_markdown.split("\n").map(line => {
    const m = line.match(/^(\s*)- \[(\d+)\] (AX\w+)(?: "([^"]*)")?(?: = "([^"]*)")?/);
    if (!m) return null;
    const id = (line.match(/\[id=([^ \]]+)/) || [])[1];
    return {depth: m[1].length, token: state.snapshot_id + ":" + m[2], role: m[3], label: m[4], value: m[5], id};
  }).filter(Boolean);
}
async function byId(id) {
  return (await rows(id)).filter(r => r.id && r.id.startsWith(id));
}
async function menuOf(id, query = "AXMenuItem") {
  // An open pop-up's menu sits under it in the tree; a query keeps matches and their ancestors.
  // Query by the wanted title where possible: "AXMenuItem" also matches the hundreds of items in
  // Xcode's menu bar, and that read can run out of time or elements before reaching the pop-up.
  const all = await rows(query, 7, 60000);
  const at = all.findIndex(r => r.id === id);
  if (at < 0) return [];
  const items = [];
  for (let i = at + 1; i < all.length && all[i].depth > all[at].depth; i++) {
    if (all[i].role === "AXMenuItem") items.push(all[i]);
  }
  return items;
}
async function pick(id, label, settle) {
  // label: one menu item title, a list of acceptable titles, or null for the first item.
  const labels = label === null ? null : [].concat(label);
  const [popup] = await byId(id);
  if (!popup) return {id, missing: true};
  if (labels && labels.includes(popup.value)) return {id, value: popup.value, changed: false};
  // Without a label the goal is the "All …" choice; nothing to do when it already shows.
  if (!labels && (popup.value || "").startsWith("All ")) return {id, value: popup.value, changed: false};
  await app.click(popup.token);
  // The menu can take a moment to appear in the tree, more so right after the list reloads.
  // Without a label the goal is the "All …" choice, the first item on every filter but the period.
  const queries = labels || ["All "];
  const matches = i => labels ? labels.includes(i.label) : i.label.startsWith("All ");
  let target = null;
  for (let attempt = 0; attempt < 4 && !target; attempt++) {
    await cua.sleep(700 + attempt * 800);
    for (const q of queries) {
      target = (await menuOf(id, q)).find(matches);
      if (target) break;
    }
  }
  if (!target || target.label === popup.value) {
    // Only a full read can tell a missing item from a menu that never showed up.
    const items = target ? [] : await menuOf(id);
    await app.pressKey("escape");
    if (!target && !items.length) throw new Error("could not read the menu of " + id);
    if (!target) throw new Error("no menu item " + (labels || "(first)") + " in " + id + ": " + items.map(i => i.label).join(", "));
    return {id, value: popup.value, changed: false};
  }
  await app.click(target.token);
  await cua.sleep(settle);
  return {id, value: target.label, changed: true};
}
"""


class Organizer:
    """Xcode Organizer's Crashes pane, driven through Cua Driver."""

    def __init__(self, driver):
        self.driver = driver
        self.session = f"crashes-refresh-{uuid.uuid4().hex[:8]}"
        self.pid = self.window = None

    def call(self, tool, args):
        result = subprocess.run([self.driver, "call", tool, json.dumps(args)], capture_output=True, text=True)
        try:
            return json.loads(result.stdout)
        except ValueError:
            sys.exit(f"cua-driver {tool} failed: {(result.stderr or result.stdout).strip()[:500]}")

    def js(self, body, timeout_ms=60000, **args):
        args.update(pid=self.pid, window=self.window)
        script = f"const ARGS = {json.dumps(args)};\n{ORGANIZER_JS}\n{body}"
        result = self.call("run_script", {"script": script, "session": self.session, "timeout_ms": timeout_ms, "max_calls": 500})
        if not result.get("ok"):
            error = result.get("error") or {}
            raise RuntimeError(f"line {error.get('line')}: {error.get('message', result)}")
        return result.get("value")

    def windows(self):
        listed = self.call("list_windows", {"pid": self.pid})
        return [w for w in listed.get("windows", []) if w.get("layer") == 0 and w.get("is_on_screen")]

    def find_window(self):
        for window in self.windows():
            state = self.call("get_window_state", {"pid": self.pid, "window_id": window["window_id"], "session": self.session,
                                                  "include_screenshot": False, "query": ORGANIZER_WINDOW, "timeout_ms": 5000})
            if ORGANIZER_WINDOW in state.get("tree_markdown", ""):
                return window["window_id"]
        return None

    def open(self):
        pids = subprocess.run(["pgrep", "-x", "Xcode"], capture_output=True, text=True).stdout.split()
        if not pids:
            subprocess.run(["open", "-a", "Xcode"], check=True)
            for _ in range(60):
                time.sleep(1)
                pids = subprocess.run(["pgrep", "-x", "Xcode"], capture_output=True, text=True).stdout.split()
                if pids:
                    break
            time.sleep(10)
        if not pids:
            sys.exit("Xcode did not start")
        self.pid = int(pids[0])
        self.call("start_session", {"session": self.session})
        self.window = self.find_window()
        if self.window is None:
            self.call("invoke_menu", {"pid": self.pid, "path": ["Window", "Organizer"], "session": self.session})
            for _ in range(15):
                time.sleep(1)
                self.window = self.find_window()
                if self.window:
                    break
        if self.window is None:
            sys.exit("could not open Xcode Organizer")
        self.show_crashes()

    def show_crashes(self):
        has_filters = self.js(f"return (await byId({json.dumps(TIME_PERIOD)})).length > 0;")
        if not has_filters:
            # Sidebar rows have no ids; the "Crashes" row is the one holding that text.
            self.js("""
                const state = await app.getState({include_screenshot: false, max_depth: 8, timeout_ms: 8000});
                const lines = state.tree_markdown.split("\\n");
                const at = lines.findIndex(l => l.includes('AXStaticText = "Crashes"'));
                for (let i = at; i >= 0; i--) {
                  const m = lines[i].match(/\[(\d+)\] AXRow/);
                  if (m) { await app.click(state.snapshot_id + ":" + m[1]); break; }
                }
                await cua.sleep(3000);
            """)
        if not self.js(f"return (await byId({json.dumps(TIME_PERIOD)})).length > 0;"):
            sys.exit("Organizer is open but the Crashes pane did not appear")

    def close(self):
        if self.pid:
            self.call("end_session", {"session": self.session})

    def select_product(self, platform):
        return self.js(f"""
            const name = {json.dumps(PRODUCT_NAME)};
            const suffixed = name + " " + {json.dumps(PRODUCT_SUFFIX[platform])};
            const wantIOS = {json.dumps(platform == "ios")};
            async function current() {{
              const [popup] = await byId({json.dumps(PRODUCT_POPUP)});
              const isIOS = (await byId({json.dumps(PLATFORM_FILTER)})).length > 0;
              return {{value: popup ? popup.value : null, isIOS}};
            }}
            let now = await current();
            if (now.value && now.value.startsWith(name) && now.isIOS === wantIOS) return {{value: now.value, changed: false}};
            // The bare name is only a candidate when it isn't the app already selected.
            const candidates = now.value === name ? [suffixed] : [suffixed, name];
            await pick({json.dumps(PRODUCT_POPUP)}, candidates, 6000);
            now = await current();
            if (!now.value || !now.value.startsWith(name) || now.isIOS !== wantIOS)
              throw new Error("product pop-up shows " + now.value + " with " + (now.isIOS ? "iOS" : "tvOS") + " filters");
            return {{value: now.value, changed: true}};
        """, timeout_ms=120000)

    def reset_filters(self, attempts=3):
        """Period to two weeks, products, destinations and distributions to "All". Version and build are per release."""
        for attempt in range(1, attempts + 1):
            try:
                return self._reset_filters()
            except RuntimeError as error:
                if attempt == attempts:
                    raise
                print(f"filters: retrying after {error}", flush=True)
                self.js('await app.pressKey("escape"); await cua.sleep(1000);')

    def _reset_filters(self):
        return self.js(f"""
            const log = [await pick({json.dumps(TIME_PERIOD)}, "Last Two Weeks", 6000)];
            for (const f of await byId({json.dumps(FILTER_PREFIX)})) {{
              if (![{json.dumps(TIME_PERIOD)}, {json.dumps(APP_VERSION)}, {json.dumps(APP_BUILD)}].includes(f.id) && f.role === "AXPopUpButton")
                log.push(await pick(f.id, null, 3000));
            }}
            return log;
        """, timeout_ms=120000)

    def select_version(self, version, attempts=3):
        """Pick one release, all of its builds. "ok", "missing" (not in the menu) or "failed".

        The driver now and then refuses a click or reads the menu before it appears, so a
        failure is retried; one that persists is reported rather than ending the run.
        """
        for attempt in range(1, attempts + 1):
            try:
                self._select_version(version)
                return "ok"
            except RuntimeError as error:
                if "no menu item" in str(error):
                    print(f"{version}: not in Organizer's version menu, skipped", flush=True)
                    return "missing"
                if attempt == attempts:
                    print(f"{version}: could not be selected ({error}), skipped", flush=True)
                    self.js('await app.pressKey("escape"); await cua.sleep(1000);')
                    return "failed"
                print(f"{version}: retrying after {error}", flush=True)
                self.js('await app.pressKey("escape"); await cua.sleep(1000);')

    def _select_version(self, version):
        return self.js(f"""
            const log = [await pick({json.dumps(APP_VERSION)}, {json.dumps([version, "Version " + version])}, 6000)];
            log.push(await pick({json.dumps(APP_BUILD)}, null, 4000));
            return log;
        """, timeout_ms=120000)

    def selected(self):
        """The selected crash point's name, which Organizer puts in the inspector's Notes title field."""
        return self.js("""
            // The list's search box is the other text field ("Show crasn logs filter", sic).
            const fields = (await rows("AXTextField")).filter(f => f.role === "AXTextField" && f.id !== "filter" && f.value && f.value !== "Filter");
            return fields.length ? fields[0].value : null;
        """)

    def wait_for_change(self, name, timeout=SELECT_TIMEOUT, poll=0.5):
        deadline = time.time() + timeout
        while time.time() < deadline:
            time.sleep(poll)
            current = self.selected()
            if current and current != name:
                return current
        return None

    def move(self, key="down"):
        self.js(f"""
            const [table] = await byId({json.dumps(POINTS_TABLE)});
            if (!table) throw new Error("crash list not found");
            await cua.call("press_key", {{pid: ARGS.pid, element_token: table.token, key: {json.dumps(key)}}});
        """)

    def first_row(self, limit=200):
        """Organizer keeps the previous selection across filter changes, so walk up to the top."""
        name = self.selected()
        for _ in range(limit):
            self.move("up")
            moved = self.wait_for_change(name, timeout=3, poll=0.3)
            if not moved:
                return name
            name = moved
        return name


def newest_write(platform):
    newest = 0
    for root, _, files in os.walk(os.path.join(PRODUCTS, PLATFORMS[platform], "Crashes", "Points")):
        for name in files:
            try:
                newest = max(newest, os.path.getmtime(os.path.join(root, name)))
            except OSError:
                pass
    return newest


def wait_for_download(platform, since):
    """Wait until Organizer has written something for the selection and then gone quiet."""
    first, deadline = time.time() + FIRST_WRITE, time.time() + DOWNLOAD_TIMEOUT
    while time.time() < deadline:
        newest = newest_write(platform)
        if newest <= since and time.time() > first:
            return False
        if newest > since and time.time() - newest >= DOWNLOAD_QUIET:
            return True
        time.sleep(0.5)
    return True


def walk(organizer, platform, label, max_rows):
    """Select every row of the current list, top to bottom, waiting for each download."""
    started = mark = time.time()
    visited = []
    # With "No Crash Logs" nothing is selected, so there is no crash name to read.
    if not organizer.wait_for_change(None, timeout=5):
        print(f"{label}: no crashes in the last two weeks", flush=True)
        return visited
    name = organizer.first_row()
    while name and len(visited) < max_rows:
        downloaded = wait_for_download(platform, mark)
        visited.append((name, downloaded))
        print(f"{label} {len(visited):3}: {name}{'' if downloaded else '  (no new data)'}", flush=True)
        moved = None
        # The last row ignores Down; one retry tells that apart from a dropped key press.
        for _ in range(2):
            mark = time.time()
            organizer.move("down")
            moved = organizer.wait_for_change(name)
            if moved:
                break
        if not moved:
            break
        name = moved
    print(f"{label}: selected {len(visited)} crash points in {time.time() - started:.0f}s", flush=True)
    return visited


def cmd_refresh(args):
    driver = shutil.which("cua-driver") or os.path.expanduser("~/.local/bin/cua-driver")
    if not os.path.exists(driver):
        sys.exit("cua-driver not found: install it from https://cua.ai/docs/cua-driver, then run `cua-driver permissions grant`")
    organizer = Organizer(driver)
    failed, visited = [], []
    try:
        organizer.open()
        for platform in args.platforms:
            organizer.select_product(platform)
            organizer.reset_filters()
            for version in releases(platform, args.releases):
                result = organizer.select_version(version)
                if result == "failed":
                    failed.append(f"{platform} {version}")
                if result != "ok":
                    continue
                visited += walk(organizer, platform, f"{platform} {version}", args.max_rows)
    finally:
        organizer.close()
    # A point fetched earlier in the same Xcode session reports no new download, so judge
    # freshness by Apple's refresh time in the cache rather than by this run's writes.
    recent = dt.datetime.now(dt.timezone.utc) - dt.timedelta(hours=FRESH_HOURS)
    fresh = sum(1 for platform in args.platforms for p in load_points(platform) if p["refreshed"] and p["refreshed"] >= recent)
    print(f"refresh: {len(visited)} crash points selected, {fresh} with data from the last {FRESH_HOURS}h", flush=True)
    status = 0
    if failed:
        print(f"refresh: not covered, run again: {', '.join(failed)}", flush=True)
        status = 1
    # Organizer serves most points from cache for a long-running Xcode session (2026-W44:
    # 62 of 64 after 11 days); a restart makes it fetch again.
    if visited and fresh < len(visited) / 2:
        print("refresh: Organizer served mostly cached data. Quit and reopen Xcode, then run refresh again.", flush=True)
        status = 1
    return status


def cmd_status(args):
    now = dt.datetime.now(dt.timezone.utc)
    stale = False
    for platform in args.platforms:
        points = load_points(platform)
        refreshed = max((p["refreshed"] for p in points if p["refreshed"]), default=None)
        logs = sum(len(p["logs"]) for p in points)
        if refreshed is None:
            print(f"{platform}: no Organizer data under {os.path.join(PRODUCTS, PLATFORMS[platform])}")
            stale = True
            continue
        age = (now - refreshed).days
        is_stale = age > args.max_age_days
        stale |= is_stale
        print(f"{platform}: refreshed {refreshed:%Y-%m-%d %H:%M} UTC ({age}d ago){' STALE' if is_stale else ''}, "
              f"releases {', '.join(releases(platform, args.releases))}, {len(points)} signatures, {logs} logs")
    return 1 if stale else 0


def cmd_report(args):
    text = render_report(args.platforms, load_tracker(args.tracker), args.releases)
    if args.output:
        with open(args.output, "w") as f:
            f.write(text)
        print(f"wrote {args.output}")
    else:
        sys.stdout.write(text)
    return 0


def glab(path, method="GET", input_path=None, check=True):
    command = ["glab", "api", "--method", method, path]
    if input_path:
        command += ["--input", input_path, "-H", "Content-Type: application/octet-stream"]
    result = subprocess.run(command, capture_output=True)
    if check and result.returncode != 0:
        sys.exit(f"glab api {method} {path} failed: {result.stderr.decode().strip() or result.stdout.decode()[:300]}")
    return result


def archived_packages():
    result = glab(f"projects/{GITLAB_PROJECT}/packages?package_type=generic&package_name={PACKAGE}&per_page=100")
    return [p for p in json.loads(result.stdout or b"[]") if p["name"] == PACKAGE]


def archived_logs(packages):
    names = set()
    for package in packages:
        result = glab(f"projects/{GITLAB_PROJECT}/packages/generic/{PACKAGE}/{package['version']}/{INDEX_FILE}", check=False)
        if result.returncode == 0:
            names.update(line.split("/")[-1] for line in result.stdout.decode().splitlines() if line)
    return names


def log_version(path):
    try:
        with open(path, errors="replace") as f:
            match = LOG_VERSION.search(f.read(4096))
    except OSError:
        return None
    return match.group(1) if match else None


def log_date(name):
    match = LOG_DATE.match(name)
    return dt.date.fromisoformat(match.group(1)) if match else dt.date.min


def cmd_archive(args):
    today = dt.date.today()
    week = args.week or "{}-W{:02d}".format(*today.isocalendar()[:2])
    packages = archived_packages()
    existing = {p["version"] for p in packages}
    # A second run in the same week gets its own version rather than mixing uploads.
    base_week, n = week, 2
    while week in existing:
        week, n = f"{base_week}.{n}", n + 1
    done = archived_logs(packages)

    oldest = today - dt.timedelta(days=args.keep_days)
    entries, metadata = [], []
    for platform in args.platforms:
        versions = set(releases(platform, args.releases))
        for p in load_points(platform):
            new = {name: path for name, path in p["logs"].items()
                   if name not in done and log_date(name) >= oldest and log_version(path) in versions}
            if not new:
                continue
            metadata.append({k: v for k, v in p.items() if k not in ("logs", "refreshed")} | {"logs": sorted(new)})
            for name, path in sorted(new.items()):
                entries.append((f"{platform}/{p['process']}/{p['signature']}/{name}", path))

    cutoff = dt.datetime.now(dt.timezone.utc) - dt.timedelta(days=args.keep_days)
    expired = [p for p in packages if parse_time(p["created_at"][:19] + "Z") < cutoff and p["version"] != week]

    print(f"{len(entries)} new logs across {len(metadata)} signatures -> {PACKAGE}/{week}")
    for p in expired:
        print(f"prune {PACKAGE}/{p['version']} (created {p['created_at'][:10]})")
    if args.dry_run:
        return 0

    if entries:
        with tempfile.TemporaryDirectory() as tmp:
            archive = os.path.join(tmp, f"crash-logs-{week}.zip")
            with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as zf:
                for arcname, path in entries:
                    zf.write(path, arcname)
                zf.writestr("signatures.json", json.dumps(metadata, indent=1))
            index = os.path.join(tmp, INDEX_FILE)
            with open(index, "w") as f:
                f.write("\n".join(arcname for arcname, _ in entries) + "\n")
            base = f"projects/{GITLAB_PROJECT}/packages/generic/{PACKAGE}/{week}"
            glab(f"{base}/{os.path.basename(archive)}", "PUT", archive)
            glab(f"{base}/{INDEX_FILE}", "PUT", index)
        print(f"uploaded {PACKAGE}/{week} ({len(entries)} logs)")
    for p in expired:
        glab(f"projects/{GITLAB_PROJECT}/packages/{p['id']}", "DELETE")
        print(f"pruned {PACKAGE}/{p['version']}")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("-p", "--platform", choices=[*PLATFORMS, "all"], default="all")
    parser.add_argument("--releases", type=int, default=RELEASE_COUNT, help=f"how many recent releases to cover (default {RELEASE_COUNT})")
    sub = parser.add_subparsers(dest="command", required=True)

    refresh = sub.add_parser("refresh", help="make Xcode Organizer download the last two weeks of crashes in each covered release")
    refresh.add_argument("--max-rows", type=int, default=200)
    refresh.set_defaults(run=cmd_refresh)

    status = sub.add_parser("status", help="show how fresh the Organizer cache is")
    status.add_argument("--max-age-days", type=int, default=STALE_DAYS)
    status.set_defaults(run=cmd_status)

    report = sub.add_parser("report", help="ranked markdown report")
    report.add_argument("-o", "--output")
    report.add_argument("--tracker", default=TRACKER)
    report.set_defaults(run=cmd_report)

    archive = sub.add_parser("archive", help="upload new logs to the GitLab package registry")
    archive.add_argument("--week", help="package version, default the current ISO week (2026-W43)")
    archive.add_argument("--keep-days", type=int, default=KEEP_DAYS)
    archive.add_argument("--dry-run", action="store_true")
    archive.set_defaults(run=cmd_archive)

    args = parser.parse_args()
    args.platforms = list(PLATFORMS) if args.platform == "all" else [args.platform]
    return args.run(args)


if __name__ == "__main__":
    sys.exit(main())
