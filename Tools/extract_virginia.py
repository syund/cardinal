#!/usr/bin/env python3
# Copyright (c) 2026 Samuel Yund.
# This Source Code Form is subject to the terms of the Mozilla Public License,
# v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
# license was not distributed with this file, see the LICENSE file at
# https://github.com/syund/cardinal.

"""Writes virginia.json, the outline of Virginia, land and the water the Census counts as its own
(the Chesapeake Bay and the coast), from the Census Bureau's TIGERweb service.

  python3 -I Tools/extract_virginia.py

Trip maps show the airspace that touches this outline and none of the rest. The outline is
simplified to about a quarter of a nautical mile, like the airspace. The app never downloads it."""
import datetime, json, os, urllib.parse, urllib.request

URL = "https://tigerweb.geo.census.gov/arcgis/rest/services/TIGERweb/State_County/MapServer/0/query"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                   "Packages/CardinalCore/Sources/CardinalCore/Resources/virginia.json")

params = {"where": "STATE='51'", "outFields": "NAME", "f": "geojson", "outSR": 4326,
          "maxAllowableOffset": 0.004, "geometryPrecision": 3}
with urllib.request.urlopen(URL + "?" + urllib.parse.urlencode(params), timeout=120) as r:
    data = json.load(r)
features = data.get("features", [])
if len(features) != 1 or features[0]["geometry"]["type"] != "Polygon" or features[0]["properties"]["NAME"] != "Virginia":
    raise SystemExit("TIGERweb did not return Virginia as one polygon; check the service.")
ring = features[0]["geometry"]["coordinates"][0]
if ring[0] == ring[-1]:
    ring = ring[:-1]
flat = []
for lon, lat in ring:
    flat += [round(lat, 3), round(lon, 3)]
doc = {"version": 1, "source": "US Census Bureau TIGERweb, State_County layer 0 (Virginia, land and water)",
       "retrieved": datetime.date.today().isoformat(), "ring": flat}
with open(OUT, "w") as f:
    json.dump(doc, f, separators=(",", ":"))
    f.write("\n")
print(f"virginia.json: {len(ring)} points")
