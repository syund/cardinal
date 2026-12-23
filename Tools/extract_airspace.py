#!/usr/bin/env python3
# Copyright (c) 2026 Samuel Yund.
# This Source Code Form is subject to the terms of the Mozilla Public License,
# v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
# license was not distributed with this file, see the LICENSE file at
# https://github.com/syund/cardinal.

"""Writes airspace.json and frz.json, the data behind "Avoid MOAs" and "Avoid restricted areas".

  python3 -I Tools/extract_airspace.py

airspace.json holds the FAA's Special Use Airspace (MOAs, restricted and prohibited areas) from
the public Special_Use_Airspace feature service on ArcGIS, with each boundary simplified to about
a quarter of a nautical mile. Only an area's outer ring is kept and exclusion areas (the cut-outs
inside an area) are dropped, so but for that quarter mile the app avoids more than the FAA's outline.
A floor given above ground level is compared as if it were above sea level, which also avoids more,
and is marked so the app can name it as above ground. A ceiling given above ground level counts as
unlimited, since the ground's height there isn't known.
Times of use are not kept: every area counts as always active.

frz.json is the Washington DC Flight Restricted Zone, built from the corner points in
14 CFR 93.335, and the radius of the SFRA around it. For the airports based inside the zone it
holds the stretch of the boundary the FRZ NOTAM lets each one leave by, and the field each one's
VFR arrivals route by under 93.343(e), placed from homes.json (run Tools/extract_homes.py first).

Run it at each release (the FAA publishes on a 56-day cycle) and read the diff. The app never
downloads this data."""
import datetime, json, math, os, sys, urllib.parse, urllib.request

SERVICE = "https://services6.arcgis.com/ssFJjBXIUyZDrSYZ/arcgis/rest/services/Special_Use_Airspace/FeatureServer/0"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                   "Packages/CardinalCore/Sources/CardinalCore/Resources")
KINDS = {"MOA": "moa", "R": "restricted", "P": "prohibited"}
UNLIMITED = 99999


def get(url, params):
    with urllib.request.urlopen(url + "?" + urllib.parse.urlencode(params), timeout=120) as r:
        return json.load(r)


def feet(value, unit):
    """An altitude in feet. FAA data marks "unlimited" as -9998 and gives flight levels as hundreds of feet."""
    try:
        v = float(value)
    except (TypeError, ValueError):
        return None
    if v < 0:
        return None
    return v * 100 if unit == "FL" else v


def areas():
    where = "TYPE_CODE IN ('MOA','R','P')"
    data = get(SERVICE + "/query", {
        "where": where, "f": "geojson", "outSR": 4326, "maxAllowableOffset": 0.004, "geometryPrecision": 3,
        "outFields": "NAME,TYPE_CODE,UPPER_VAL,UPPER_UOM,LOWER_VAL,LOWER_UOM,LOWER_CODE,UPPER_CODE,EXCLUSION"})
    if data.get("exceededTransferLimit"):
        sys.exit("The FAA service returned a partial list; page the query.")
    out = []
    for f in data["features"]:
        p, g = f["properties"], f["geometry"]
        if p["EXCLUSION"] in ("1", 1) or not g or g["type"] != "Polygon":
            continue
        lo = feet(p["LOWER_VAL"], p["LOWER_UOM"])
        hi = None if p["UPPER_CODE"] == "SFC" else feet(p["UPPER_VAL"], p["UPPER_UOM"])
        ring = g["coordinates"][0]
        if ring[0] == ring[-1]:
            ring = ring[:-1]
        if len(ring) < 3:
            continue
        flat = []
        for lon, lat in ring:
            flat += [round(lat, 3), round(lon, 3)]
        area = {"n": p["NAME"].strip(), "k": KINDS[p["TYPE_CODE"]], "lo": int(lo or 0),
                "hi": int(hi) if hi is not None else UNLIMITED, "ring": flat}
        if p["LOWER_CODE"] == "SFC" and lo:
            area["agl"] = True
        out.append(area)
    out.sort(key=lambda a: (a["k"], a["n"], a["lo"]))
    return out


# MARK: The DC Flight Restricted Zone (14 CFR 93.335)

DCA = (38.8594, -77.0364)  # Washington VOR/DME
RADIALS_FROM_TRUE = 9  # the VOR's radials read 9 degrees more than true bearings


def dms(d, m, s):
    return d + m / 60 + s / 3600


def project(bearing, nm):
    """The point `nm` from DCA on a true bearing."""
    lat0, lon0 = map(math.radians, DCA)
    b, dist = math.radians(bearing), nm / 3440.065
    lat = math.asin(math.sin(lat0) * math.cos(dist) + math.cos(lat0) * math.sin(dist) * math.cos(b))
    lon = lon0 + math.atan2(math.sin(b) * math.sin(dist) * math.cos(lat0), math.cos(dist) - math.sin(lat0) * math.sin(lat))
    return math.degrees(lat), math.degrees(lon)


def bearing_from_dca(point):
    lat0, lon0, lat, lon = map(math.radians, (*DCA, *point))
    y = math.sin(lon - lon0) * math.cos(lat)
    x = math.cos(lat0) * math.sin(lat) - math.sin(lat0) * math.cos(lat) * math.cos(lon - lon0)
    return math.degrees(math.atan2(y, x)) % 360


def arc(radius, start, end, step=3):
    """Points on an arc, clockwise from one bearing to another."""
    span = (end - start) % 360
    n = max(2, math.ceil(span / step))
    return [project((start + span * i / n) % 360, radius) for i in range(n + 1)]


def true_bearing(radial):
    return (radial - RADIALS_FROM_TRUE) % 360


def frz():
    # The corners as the regulation gives them, by coordinates: the 311 radial at 15 nm, the 15 nm
    # arc to the 002, lines to the 049 at 14 nm and the 064 at 13 nm, the 13 nm arc to the 276, and
    # north to the start.
    r311 = (dms(38, 59, 31), -dms(77, 18, 30))
    r002 = (dms(39, 6, 28), -dms(77, 4, 32))
    r049 = (dms(39, 2, 18), -dms(76, 50, 38))
    r064 = (dms(38, 59, 1), -dms(76, 48, 32))
    r276 = (dms(38, 50, 53), -dms(77, 18, 48))
    for radial, corner in [(311, r311), (2, r002), (49, r049), (64, r064), (276, r276)]:
        off = (bearing_from_dca(corner) - true_bearing(radial) + 180) % 360 - 180
        assert abs(off) < 0.5, f"the {radial} radial's corner is {off:.1f} degrees off"
    ring = [r311] + arc(15, bearing_from_dca(r311), bearing_from_dca(r002))[1:-1] + [r002, r049]
    ring += [r064] + arc(13, bearing_from_dca(r064), bearing_from_dca(r276))[1:-1] + [r276]
    # The NOTAM exits are stretches of this boundary. College Park leaves between the 345 radial at
    # 15 nm and the 105 radial at 13 nm; Potomac Airfield between the 123 and 202 radials at 13 nm.
    def stretch(a, b):
        a, b = true_bearing(a), true_bearing(b)
        span = (b - a) % 360
        return [[round(p[0], 4), round(p[1], 4)] for p in ring if 0 <= (bearing_from_dca(p) - a) % 360 <= span]
    # 93.343(e): College Park arrivals route by Freeway, Potomac Airfield's by Maryland Airport (the
    # rule also allows the Nottingham VORTAC, which is not in the FAA airport data used here).
    with open(os.path.join(OUT, "homes.json")) as f:
        fields = {row[0]: row for row in json.load(f)["fields"]}
    def field(ident):
        return [round(fields[ident][4], 4), round(fields[ident][5], 4)]
    return {
        "center": list(DCA),
        "sfraRadiusNM": 30,
        "ring": [[round(p[0], 4), round(p[1], 4)] for p in ring],
        "exits": {"KCGS": stretch(345, 105), "KVKX": stretch(123, 202)},
        "arrivals": {"KCGS": field("W00"), "KVKX": field("2W5")},
        "source": "14 CFR 93.335 and 93.343, and the FRZ NOTAM of 2020; check the current NOTAM at each refresh.",
    }


layer = get(SERVICE, {"f": "json"})
edited = layer.get("editingInfo", {}).get("dataLastEditDate")
stamp = datetime.datetime.fromtimestamp(edited / 1000, datetime.timezone.utc).date().isoformat() if edited else None
data = areas()
doc = {"version": 1, "source": "FAA Special Use Airspace, public ArcGIS feature service",
       "dataEdited": stamp, "retrieved": datetime.date.today().isoformat(), "areas": data}
with open(os.path.join(OUT, "airspace.json"), "w") as f:
    json.dump(doc, f, separators=(",", ":"))
    f.write("\n")
with open(os.path.join(OUT, "frz.json"), "w") as f:
    json.dump(frz(), f, separators=(",", ":"))
    f.write("\n")
by_kind = {}
for a in data:
    by_kind[a["k"]] = by_kind.get(a["k"], 0) + 1
print(f"airspace.json: {len(data)} areas {by_kind}, FAA data edited {stamp}")
print("frz.json written")
