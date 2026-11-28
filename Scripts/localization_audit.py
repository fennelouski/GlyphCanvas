#!/usr/bin/env python3
"""Check bundle locale coverage, catalog keys, and runtime format arguments."""

import argparse
from collections import Counter
import json
from pathlib import Path
import re
import subprocess
import sys


REPO = Path(__file__).resolve().parents[1]
TABLES = ("Localizable", "InfoPlist")
FORMAT = re.compile(r"%(?:(\d+)\$)?(?: (ll[du]|l[du]|\.\d+f|[@fdu]) | (%))", re.X)


def read_strings(path):
    raw = subprocess.check_output(["plutil", "-convert", "json", "-o", "-", str(path)])
    return json.loads(raw)


def format_signature(value):
    arguments = []
    literal_percents = 0
    for match in FORMAT.finditer(value):
        index, kind, literal = match.groups()
        if literal:
            literal_percents += 1
        else:
            arguments.append((int(index) if index else len(arguments) + 1, kind))
    return Counter(arguments), literal_percents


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
    if regions != folders:
        errors.append(f"Project regions missing resources: {sorted(regions - folders)}")
        errors.append(f"Resources missing project regions: {sorted(folders - regions)}")

    counts = {}
    for table in TABLES:
        source = read_strings(REPO / f"GlyphCanvas/en.lproj/{table}.strings")
        counts[table] = len(source)
        if args.derived_data and table == "Localizable":
            extracted = extracted_keys(args.derived_data)
            if not extracted:
                errors.append("No extracted application strings found in the supplied build directories.")
            for key in sorted(extracted - source.keys()):
                errors.append(f"Missing English source key: {key!r}")

        for region in sorted(folders):
            path = REPO / f"GlyphCanvas/{region}.lproj/{table}.strings"
            try:
                catalog = read_strings(path)
            except (OSError, subprocess.CalledProcessError, ValueError) as error:
                errors.append(f"{path}: {error}")
                continue

            for key in sorted(source.keys() - catalog.keys()):
                errors.append(f"{region}/{table}: missing {key!r}")
            for key in sorted(catalog.keys() - source.keys()):
                errors.append(f"{region}/{table}: unexpected {key!r}")
            for key in source.keys() & catalog.keys():
                expected, actual = source[key], catalog[key]
                if re.search(r"[\x80-\x9f\ufffd]", actual):
                    errors.append(f"{region}/{table}: malformed text for {key!r}")
                if expected and not actual.strip():
                    errors.append(f"{region}/{table}: blank translation for {key!r}")
                if format_signature(actual) != format_signature(expected):
                    errors.append(f"{region}/{table}: format arguments differ for {key!r}")

    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print(f"Validated {len(regions)} locales, {counts['Localizable']} interface strings, "
          f"and {counts['InfoPlist']} permission prompts per locale.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
