#!/usr/bin/env python3
# Copyright (c) 2026 Samuel Yund.
# This Source Code Form is subject to the terms of the Mozilla Public License,
# v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
# license was not distributed with this file, see the LICENSE file at
# https://github.com/syund/cardinal.

"""Checks catalog.json against the FAA's airport data (the public US_Airport feature service on
ArcGIS). Reports airports the FAA lacks, marks closed or private-use, positions more than
0.5 nm from the FAA reference point, and public-use Virginia airports the catalog does not list.
  python3 -I Tools/check_catalog.py            # report only
  python3 -I Tools/check_catalog.py --apply    # also rewrite catalog.json with the FAA positions
Run before each release. The FAA data is the authority the printed passport also follows."""
import json, math, os, re, sys, urllib.parse, urllib.request

URL = "https://services6.arcgis.com/ssFJjBXIUyZDrSYZ/arcgis/rest/services/US_Airport/FeatureServer/0/query"
PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                    "Packages/CardinalCore/Sources/CardinalCore/Resources/catalog.json")
TOLERANCE_NM = 0.5


def query(where):
    params = {"where": where, "outFields": "IDENT,ICAO_ID,NAME,LATITUDE,LONGITUDE,STATE,TYPE_CODE,PRIVATEUSE,OPERSTATUS",
              "returnGeometry": "false", "resultRecordCount": "2000", "f": "json"}
    with urllib.request.urlopen(URL + "?" + urllib.parse.urlencode(params), timeout=90) as r:
        data = json.load(r)
    if "error" in data:
        sys.exit(f"FAA query failed: {data['error']}")
    return [f["attributes"] for f in data["features"]]


def dms(s):
    m = re.match(r"(\d+)-(\d+)-([\d.]+)([NSEW])", s)
    v = int(m[1]) + int(m[2]) / 60 + float(m[3]) / 3600
    return -v if m[4] in "SW" else v


def nm(a, b):
    r = math.radians
    s = math.sin(r(b[0] - a[0]) / 2) ** 2 + math.cos(r(a[0])) * math.cos(r(b[0])) * math.sin(r(b[1] - a[1]) / 2) ** 2
    return 2 * 3440.065 * math.asin(math.sqrt(s))


def faa_key(i):
    return i[1:] if len(i) == 4 and i.startswith("K") else i


catalog = json.load(open(PATH))
ids = [a["id"] for a in catalog["airports"]]
quoted = ",".join("'%s'" % faa_key(i) for i in ids)
found = {a["IDENT"]: a for a in query(f"IDENT IN ({quoted})")}
va_public = [a for a in query("STATE='VA' AND TYPE_CODE IN ('AD','SP') AND PRIVATEUSE=0")]

moved = 0
print(f"catalog: {len(ids)} airports, {len(catalog['museums'])} museums")
for a in catalog["airports"]:
    f = found.get(faa_key(a["id"]))
    if not f:
        print(f"  MISSING   {a['id']} {a['name']}: not in the FAA data"); continue
    flags = []
    if f["PRIVATEUSE"]: flags.append("private use")
    if f["OPERSTATUS"] != "OPERATIONAL": flags.append(f["OPERSTATUS"].lower())
    d = nm((a["lat"], a["lon"]), (dms(f["LATITUDE"]), dms(f["LONGITUDE"])))
    if d > TOLERANCE_NM:
        flags.append(f"{d:.1f} nm from FAA position")
        if "--apply" in sys.argv:
            a["lat"], a["lon"] = round(dms(f["LATITUDE"]), 4), round(dms(f["LONGITUDE"]), 4)
            moved += 1
    if flags: print(f"  CHECK     {a['id']} {a['name']}: {', '.join(flags)}")

listed = {faa_key(i) for i in ids}
for f in sorted(va_public, key=lambda f: f["IDENT"]):
    if f["IDENT"] not in listed:
        kind = "seaplane base" if f["TYPE_CODE"] == "SP" else "airport"
        print(f"  NOT LISTED {f['IDENT']} {f['NAME']} ({kind}, public use in Virginia)")

if moved:
    with open(PATH, "w") as out:
        json.dump(catalog, out, indent=1)
        out.write("\n")
    print(f"rewrote {moved} positions in catalog.json")
