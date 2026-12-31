#!/usr/bin/env python3
"""Check bundle locale coverage, catalog keys, and runtime format arguments."""

import argparse
from collections import Counter
import json
from pathlib import Path
import plistlib
import re
import subprocess
import sys

from localization_coverage import APP, PROMPTS, PLATFORMS, check_examples, check_store, check_text, exact


REPO = Path(__file__).resolve().parents[1]
TABLES = ("Localizable", "InfoPlist")
FORMAT = re.compile(r"%(?:(\d+)\$)?(?: (ll[du]|l[du]|\.\d+f|[@fdu]) | (%))", re.X)


def read_strings(path):
    # plutil silently collapses duplicate keys. Check the unparsed declarations as well.
    declarations = re.findall(r'^\s*("(?:[^"\\]|\\.)*")\s*=', path.read_text(encoding="utf-8"), re.M)
    raw = subprocess.check_output(["/usr/bin/plutil", "-convert", "json", "-o", "-", str(path)])
    parsed = json.loads(raw)
    if len(declarations) != len(parsed):
        raise ValueError(f"{path}: duplicate or unreadable declarations")
    return parsed


def format_signature(value):
    arguments = []
    literal_percents = 0
    positions = set()
    if "%" in FORMAT.sub("", value):
        raise ValueError(f"Malformed format in {value!r}")
    for match in FORMAT.finditer(value):
        index, kind, literal = match.groups()
        if literal:
            literal_percents += 1
        else:
            positions.add(bool(index))
            arguments.append((int(index) if index else len(arguments) + 1, kind))
    if len(positions) > 1:
        raise ValueError(f"Mixed positional and sequential arguments in {value!r}")
    if any(i < 1 for i, _ in arguments):
        raise ValueError(f"Invalid format index in {value!r}")
    return Counter(arguments), literal_percents


def check_translation(region, table, key, expected, actual):
    context = f"{region}/{table}/{key}"
    if key or actual:
        check_text(region, actual, context)
    if format_signature(actual) != format_signature(expected):
        raise ValueError(f"{context}: format arguments differ")
    for token in ("PNG", "GIF"):
        if token in expected and token not in actual.upper():
            raise ValueError(f"{context}: missing {token}")
    if region.startswith("en") or expected != actual:
        return
    # Product names and units are shared. Flag complete English phrases, not cognates.
    text = FORMAT.sub("", expected)
    if table == "InfoPlist" or (len(re.findall(r"[A-Za-z]{3,}", text)) > 1 and key not in {
            "GitHub README", "Tenor / GIPHY", "TikTok / Reels (9:16)", "X (Twitter)"}):
        raise ValueError(f"{context}: untranslated English phrase")


def extracted_keys(paths):
    keys = set()
    for path in paths:
        for file in path.glob("**/GlyphCanvas.build/**/Objects-normal/*/*.stringsdata"):
            tables = json.loads(file.read_text()).get("tables", {})
            keys.update(entry["key"] for entry in tables.get("Localizable", []))
    return keys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--derived-data", nargs="+", type=Path, help="Check against Swift extraction from one or more builds")
    args = parser.parse_args()

    project = (REPO / "GlyphCanvas.xcodeproj/project.pbxproj").read_text()
    region_list = re.search(r"knownRegions\s*=\s*\(([^)]*)\)", project)[1]
    regions = {part.strip().strip('"') for part in region_list.split(",")} - {"", "Base"}
    folders = {path.stem for path in (REPO / "GlyphCanvas").glob("*.lproj")}
    errors = []
    exact(regions, APP, "Xcode languages")
    exact(folders, APP, "App resources")
    sdk_names = {"iphoneos", "iphonesimulator", "macosx", "xros", "xrsimulator"}
    targets = re.findall(r'SUPPORTED_PLATFORMS = "([^"]+)"', project)
    if not targets or any(set(t.split()) != sdk_names for t in targets):
        raise ValueError("Review localization coverage for the changed platform targets")
    families = re.findall(r'TARGETED_DEVICE_FAMILY = "([^"]+)"', project)
    if not families or any(set(f.split(",")) != {"1", "2", "7"} for f in families):
        raise ValueError("Review localization coverage for the changed device families")
    with (REPO / "GlyphCanvas/Info.plist").open("rb") as file:
        exact({k for k in plistlib.load(file) if k.endswith("UsageDescription")}, PROMPTS, "Info.plist")
    examples = check_examples(REPO)
    store = check_store(REPO)
    counts = {}
    for table in TABLES:
        source = read_strings(REPO / f"GlyphCanvas/en.lproj/{table}.strings")
        counts[table] = len(source)
        if table == "InfoPlist":
            exact(source, PROMPTS, "Privacy prompts")
        if table == "Localizable" and not source:
            raise ValueError("Missing interface strings")
        if args.derived_data and table == "Localizable":
            extracted = set()
            for path in args.derived_data:
                found = extracted_keys([path])
                if not found:
                    errors.append(f"{path}: no extracted application strings")
                extracted.update(found)
            for key in sorted(extracted - source.keys()):
                errors.append(f"Missing English source key: {key!r}")

        for region in sorted(folders):
            path = REPO / f"GlyphCanvas/{region}.lproj/{table}.strings"
            try:
                catalog = read_strings(path)
            except (OSError, subprocess.CalledProcessError, ValueError) as error:
                errors.append(f"{path}: {error}")
                continue

            if table == "Localizable":
                for group in (("Mute", "Unmute"), ("Play", "Pause", "Stop"),
                              ("Playing", "Paused", "Stopped"),
                              ("Crop top left", "Crop top right", "Crop bottom left", "Crop bottom right"),
                              ("Pause playback", "Resume playback", "Stop playback", "Close playback")):
                    if len({catalog.get(k) for k in group}) != len(group):
                        errors.append(f"{region}: ambiguous accessibility labels for {group}")
            for key in sorted(source.keys() - catalog.keys()):
                errors.append(f"{region}/{table}: missing {key!r}")
            for key in sorted(catalog.keys() - source.keys()):
                errors.append(f"{region}/{table}: unexpected {key!r}")
            for key in source.keys() & catalog.keys():
                expected, actual = source[key], catalog[key]
                try:
                    check_translation(region, table, key, expected, actual)
                except ValueError as error:
                    errors.append(str(error))

    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print(f"Validated {len(regions)} locales, {counts['Localizable']} interface strings, "
          f"and {counts['InfoPlist']} permission prompts per locale.")
    print(f"Validated {examples} example title sets and {len(store)} listings "
          f"across {', '.join(sorted(PLATFORMS))}.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (KeyError, OSError, TypeError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"Localization audit failed: {error}")
