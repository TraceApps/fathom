#!/usr/bin/env python3
"""What Fathom is behind on: a Markdown report for the weekly tracking issue.

Covers everything Fathom is built with or talks to:
  - the Flutter SDK pin in every workflow (both AppImage arches)
  - Dart packages (needs `flutter` on PATH, run from the repo root)
  - Android: Gradle, the Android Gradle Plugin, Kotlin, Media3, Cast, mediarouter
  - GitHub Actions majors
  - the servers' APIs: Jellyfin and the *arr apps' published specs against the
    route lists the tests check Fathom's calls with (--refresh-routes rewrites
    those lists so the route tests run against today's servers)

It reports; it never changes a version. Deliberate holds are listed with their
reason so they get looked at again instead of quietly staying put.

Usage: tool/dependency_report.py [--out report.md] [--refresh-routes]
Standard library only, so it runs anywhere Python 3.9+ does.
"""

import argparse
import json
import os
import re
import subprocess
import sys
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Versions kept on purpose. Key: the name used in the tables below.
# Each was tested before it was held; re-test when its reason may have gone.
HOLDS = {
    "Flutter": "3.50 builds crash at startup on Linux when no keyring service "
    "runs (flutter_secure_storage_linux's LibsecretError escapes). Tested "
    "2026-12-05 with 3.50.2.",
    "window_manager": "0.6 rewrites it on a new native core (the 0.5 API only "
    "as a deprecated bridge) and adds a 6.6 MB native library to the Android "
    "APK; 0.7 needs Flutter 3.50. Tested 2026-12-05.",
    "flutter_rust_bridge": "smtc_windows 1.1.0's bindings were generated with "
    "2.11.1; any other runtime version stops Windows media controls "
    "registering.",
}

# Discontinued but kept, with why.
DISCONTINUED_OK = {
    "palette_generator": "no named replacement; moving off it changes the "
    "colors picked from artwork, so it needs its own look pass.",
}

STABLE = re.compile(r"^\d+(\.\d+)*$")


def get(url, accept=None):
    req = urllib.request.Request(url, headers={"User-Agent": "fathom-dependency-report"})
    if accept:
        req.add_header("Accept", accept)
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if token and url.startswith("https://api.github.com/"):
        req.add_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read()


def vkey(v):
    return [int(x) for x in re.findall(r"\d+", v)]


def newer(a, b):
    """True when version a is newer than b."""
    return vkey(a) > vkey(b)


# --- Flutter -----------------------------------------------------------------

def flutter_section():
    data = json.loads(get("https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json"))
    h = data["current_release"]["stable"]
    latest = next(r["version"] for r in data["releases"] if r["hash"] == h)
    pins = []
    for wf in sorted((ROOT / ".github/workflows").glob("*.yml")):
        text = wf.read_text()
        for m in re.finditer(r"flutter-version:\s*([\w.]+)", text):
            pins.append((wf.name, m.group(1)))
        for m in re.finditer(r"git clone[^\n]*-b\s+(\S+)\s+https://github.com/flutter/flutter", text):
            pins.append((wf.name + " (aarch64)", m.group(1)))
    by_pin = {}
    for where, pin in pins:
        by_pin.setdefault(pin, []).append(where)
    rows = []
    for pin, places in by_pin.items():
        where = ", ".join(sorted(set(places)))
        if not STABLE.match(pin):
            rows.append(("Flutter", where, pin, latest, "**unpinned**: builds take whatever is newest"))
        elif newer(latest, pin):
            rows.append(("Flutter", where, pin, latest, "behind"))
    return latest, pins, rows


# --- Dart packages -----------------------------------------------------------

def pub_section():
    out = subprocess.run(
        ["flutter", "pub", "outdated", "--json", "--show-all"],
        cwd=ROOT, capture_output=True, text=True, check=True).stdout
    data = json.loads(out[out.index("{"):])
    pubspec = (ROOT / "pubspec.yaml").read_text()
    direct = set(re.findall(r"^  ([a-z0-9_]+):", pubspec, re.M))
    # SDK packages (flutter, flutter_test...) come with Flutter itself.
    direct -= set(re.findall(r"^  ([a-z0-9_]+):\s*\n\s+sdk:", pubspec, re.M))
    rows, discontinued = [], []
    for p in data["packages"]:
        name = p["package"]
        if name not in direct:
            continue
        cur = (p.get("current") or {}).get("version")
        latest = (p.get("latest") or {}).get("version")
        upgradable = (p.get("upgradable") or {}).get("version")
        if not cur or not latest:
            continue
        if newer(latest, cur):
            how = "within its range (`flutter pub upgrade`)" if upgradable and newer(upgradable, cur) else "needs a range change"
            rows.append((name, cur, latest, how))
        try:
            info = json.loads(get(f"https://pub.dev/api/packages/{name}"))
            if info.get("isDiscontinued"):
                discontinued.append((name, info.get("replacedBy")))
        except Exception:
            pass
    return rows, discontinued


# --- Android -----------------------------------------------------------------

GOOGLE = "https://dl.google.com/android/maven2"
CENTRAL = "https://repo1.maven.org/maven2"


def maven_latest(group, artifact):
    for base in (GOOGLE, CENTRAL):
        try:
            xml = get(f"{base}/{group.replace('.', '/')}/{artifact}/maven-metadata.xml")
        except Exception:
            continue
        versions = [v.text for v in ET.fromstring(xml).iter("version") if v.text and STABLE.match(v.text)]
        if versions:
            return max(versions, key=vkey)
    return None


def android_section():
    rows = []
    app = (ROOT / "android/app/build.gradle.kts").read_text()
    variables = dict(re.findall(r'val (\w+) = "([^"]+)"', app))
    seen = set()
    for g, a, v in re.findall(r'(?:implementation|coreLibraryDesugaring)\("([\w.\-]+):([\w.\-]+):([^"]+)"\)', app):
        v = variables.get(v.lstrip("$"), v)
        key = (g, a.split("-")[0] if g == "androidx.media3" else a)
        if key in seen:
            continue
        seen.add(key)
        latest = maven_latest(g, a)
        if latest and newer(latest, v):
            rows.append((f"{g}:{a}", v, latest))
    settings = (ROOT / "android/settings.gradle.kts").read_text()
    plugins = {
        "com.android.application": ("com.android.tools.build", "gradle"),
        "org.jetbrains.kotlin.android": ("org.jetbrains.kotlin", "kotlin-gradle-plugin"),
    }
    for pid, (g, a) in plugins.items():
        m = re.search(rf'id\("{re.escape(pid)}"\) version "([^"]+)"', settings)
        if m:
            latest = maven_latest(g, a)
            if latest and newer(latest, m.group(1)):
                rows.append((pid, m.group(1), latest))
    wrapper = (ROOT / "android/gradle/wrapper/gradle-wrapper.properties").read_text()
    m = re.search(r"gradle-([\d.]+)-", wrapper)
    if m:
        latest = json.loads(get("https://services.gradle.org/versions/current"))["version"]
        if newer(latest, m.group(1)):
            rows.append(("Gradle", m.group(1), latest))
    return rows


# --- GitHub Actions ----------------------------------------------------------

def actions_section():
    used = {}
    for wf in (ROOT / ".github/workflows").glob("*.yml"):
        for repo, ref in re.findall(r"uses:\s*([\w.\-]+/[\w.\-]+)@(v\d+)\b", wf.read_text()):
            used.setdefault(repo, set()).add(ref)
    rows = []
    for repo, refs in sorted(used.items()):
        try:
            tag = json.loads(get(f"https://api.github.com/repos/{repo}/releases/latest"))["tag_name"]
        except Exception:
            continue
        latest = vkey(tag)
        if not latest:
            continue
        latest_major = latest[0]
        for ref in sorted(refs):
            if latest_major > vkey(ref)[0]:
                rows.append((repo, ref, tag))
    return rows


# --- Server APIs -------------------------------------------------------------

# Top-level paths of server plugins in the route lists (not in the spec).
PLUGIN_PATHS = {
    "jellyfin": {
        "Episode", "IntroSkipper", "Intros", "SkipButtonCss",  # Intro Skipper
        "Jellyfin.Plugin.OpenSubtitles", "MediaSegmentsApi", "Webhooks",
        "user_usage_stats",  # Playback Reporting
    },
}

SPECS = {
    "jellyfin": "https://api.jellyfin.org/openapi/jellyfin-openapi-stable.json",
    "sonarr": "https://raw.githubusercontent.com/Sonarr/Sonarr/v5-develop/src/Sonarr.Api.V3/openapi.json",
    "radarr": "https://raw.githubusercontent.com/Radarr/Radarr/develop/src/Radarr.Api.V3/openapi.json",
    "lidarr": "https://raw.githubusercontent.com/Lidarr/Lidarr/develop/src/Lidarr.Api.V1/openapi.json",
    "prowlarr": "https://raw.githubusercontent.com/Prowlarr/Prowlarr/develop/src/Prowlarr.Api.V1/openapi.json",
}

# Servers with no published spec: compare the newest release with the version
# the route list was made from.
RELEASES = {
    "bazarr": ("morpheus65535/bazarr", "test/fixtures/bazarr_routes.txt"),
}


def routes_from_spec(spec):
    out = set()
    for path, ops in spec.get("paths", {}).items():
        p = re.sub(r"\{[^}]*\}", "{}", path)
        for method in ops:
            if method.lower() in ("get", "post", "put", "delete", "patch", "head"):
                out.add(f"{method.upper()} {p}")
    return out


def routes_section(refresh):
    rows = []
    for name, url in SPECS.items():
        fixture = ROOT / f"test/fixtures/{name}_routes.txt"
        lines = fixture.read_text().splitlines()
        # Everything above the first route (comments, blank line) stays as is.
        first = next((i for i, l in enumerate(lines) if l and not l.startswith("#")), len(lines))
        header = lines[:first]
        old = {l for l in lines if l and not l.startswith("#")}
        try:
            spec = json.loads(get(url))
        except Exception as e:
            rows.append((name, "?", f"spec unavailable ({e.__class__.__name__})", "", ""))
            continue
        new = routes_from_spec(spec)
        # Some lists leave HEAD routes out (Jellyfin's); follow each list.
        if not any(r.startswith("HEAD ") for r in old):
            new = {r for r in new if not r.startswith("HEAD ")}
        # Routes from plugins on the server the list was made from (Jellyfin's
        # Intro Skipper, Playback Reporting...). The spec can't speak for
        # them, so they stay as they are. Named, so a core area the server
        # drops whole (as 10.9 did /Dlna) still shows as gone.
        def top(route):
            return route.split(" ", 1)[1].split("/")[1]
        plugin = {r for r in old if top(r) in PLUGIN_PATHS.get(name, ())}
        old_core = old - plugin
        version = spec.get("info", {}).get("version", "")
        if new != old_core:
            gone = sorted(old_core - new)
            rows.append((name, version, f"+{len(new - old_core)}", f"-{len(gone)}",
                         ", ".join(gone[:6]) + (" ..." if len(gone) > 6 else "")))
            if refresh:
                fixture.write_text("\n".join(header + sorted(new | plugin)) + "\n")
    for name, (repo, fixture) in RELEASES.items():
        made = re.search(r"\d+\.\d+(\.\d+)?", (ROOT / fixture).read_text().splitlines()[0])
        try:
            tag = json.loads(get(f"https://api.github.com/repos/{repo}/releases/latest"))["tag_name"].lstrip("v")
        except Exception:
            continue
        if made and newer(tag, made.group(0)):
            rows.append((name, tag, "new release", "", f"route list made from {made.group(0)}; check its API by hand"))
    return rows


# --- Report ------------------------------------------------------------------

def table(head, rows):
    if not rows:
        return ""
    out = ["| " + " | ".join(head) + " |", "|" + "---|" * len(head)]
    out += ["| " + " | ".join(str(c) for c in r) + " |" for r in rows]
    return "\n".join(out) + "\n"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="-")
    ap.add_argument("--refresh-routes", action="store_true")
    args = ap.parse_args()

    md, keys = [], []
    md.append("Weekly check of everything Fathom is built with or talks to "
              "(`tool/dependency_report.py`, run by `.github/workflows/dependency-report.yml`). "
              "Nothing here is changed automatically. Move each item in a branch, "
              "prove it (analyze, tests, Linux, Android and Windows builds), then merge. "
              "Windows libmpv and ffmpeg have their own weekly update pull requests.\n")

    def held(name):
        return f"held: {HOLDS[name]}" if name in HOLDS else ""

    try:
        latest, pins, rows = flutter_section()
        md.append(f"## Flutter SDK\n\nNewest stable: **{latest}**.\n")
        md.append(table(["", "Where", "Pinned", "Newest", "Note"],
                        [(a, b, c, d, e + ("; " + held("Flutter") if held("Flutter") else "")) for a, b, c, d, e in rows]))
        keys += [f"flutter:{r[2]}:{r[3]}" for r in rows]
    except Exception as e:
        md.append(f"## Flutter SDK\n\nCheck failed: {e}\n")

    try:
        rows, disc = pub_section()
        md.append("## Dart packages\n")
        md.append(table(["Package", "Locked", "Newest", "To move", "Note"],
                        [(n, c, l, how, held(n)) for n, c, l, how in rows]) or "All current.\n")
        keys += [f"pub:{n}:{l}" for n, _, l, _ in rows if n not in HOLDS]
        if disc:
            md.append("\n**Discontinued:**\n\n" + "\n".join(
                f"- {n}" + (f" (replaced by {r})" if r else "") +
                (f": kept, {DISCONTINUED_OK[n]}" if n in DISCONTINUED_OK else "")
                for n, r in disc) + "\n")
            keys += [f"discontinued:{n}" for n, _ in disc if n not in DISCONTINUED_OK]
    except Exception as e:
        md.append(f"## Dart packages\n\nCheck failed: {e}\n")

    try:
        rows = android_section()
        md.append("## Android\n")
        md.append(table(["Library or tool", "Used", "Newest stable"], rows) or "All current.\n")
        keys += [f"android:{n}:{l}" for n, _, l in rows]
    except Exception as e:
        md.append(f"## Android\n\nCheck failed: {e}\n")

    try:
        rows = actions_section()
        md.append("## GitHub Actions\n")
        md.append(table(["Action", "Used", "Newest"], rows) or "All on their newest major.\n")
        keys += [f"action:{n}:{vkey(l)[0]}" for n, _, l in rows]
    except Exception as e:
        md.append(f"## GitHub Actions\n\nCheck failed: {e}\n")

    try:
        rows = routes_section(args.refresh_routes)
        md.append("## Server APIs\n\nRoutes in today's published specs compared with the lists "
                  "`test/jellyfin_routes_test.dart` and `test/arr_routes_test.dart` check Fathom's calls "
                  "against. Removed routes matter only if Fathom calls them; the route tests below say.\n")
        md.append(table(["Server", "Spec version", "Added", "Removed", "Removed routes"], rows)
                  or "No changes.\n")
        keys += [f"api:{r[0]}:{r[1]}:{r[2]}:{r[3]}" for r in rows]
    except Exception as e:
        md.append(f"## Server APIs\n\nCheck failed: {e}\n")

    if HOLDS:
        md.append("## Held on purpose\n\n" + "\n".join(f"- **{k}**: {v}" for k, v in HOLDS.items()) + "\n")

    md.append(f"\n<!-- keys: {json.dumps(sorted(set(keys)))} -->\n")
    text = "\n".join(m for m in md if m)
    if args.out == "-":
        sys.stdout.write(text)
    else:
        Path(args.out).write_text(text)


if __name__ == "__main__":
    main()
