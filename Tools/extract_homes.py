#!/usr/bin/env python3
# Copyright (c) 2026 Samuel Yund.
# This Source Code Form is subject to the terms of the Mozilla Public License,
# v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
# license was not distributed with this file, see the LICENSE file at
# https://github.com/syund/cardinal.

"""Writes homes.json, every public-use airport and seaplane base in the FAA's US_Airport feature
service that is operational, so a pilot can pick any of them as the home field.

  python3 -I Tools/extract_homes.py

The FAA writes names the way it capitalizes them and cities in capitals, so only a city is
recased here. A field's id is its ICAO identifier when it has one (KJYO) and the FAA identifier otherwise (0V4),
the same as catalog.json. Positions are the FAA reference point. The app never downloads this."""
import datetime, json, os, re, urllib.parse, urllib.request

URL = "https://services6.arcgis.com/ssFJjBXIUyZDrSYZ/arcgis/rest/services/US_Airport/FeatureServer/0/query"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                   "Packages/CardinalCore/Sources/CardinalCore/Resources/homes.json")
PAGE = 1000


def page(offset):
    params = {"where": "TYPE_CODE IN ('AD','SP') AND PRIVATEUSE=0 AND OPERSTATUS='OPERATIONAL'",
              "outFields": "IDENT,ICAO_ID,NAME,SERVCITY,STATE", "outSR": 4326, "orderByFields": "OBJECTID",
              "resultOffset": offset, "resultRecordCount": PAGE, "f": "json"}
    with urllib.request.urlopen(URL + "?" + urllib.parse.urlencode(params), timeout=120) as r:
        return json.load(r)


def name(s):
    return " ".join((s or "").split())


def city(s):
    """ "COEUR D'ALENE" as "Coeur D'Alene", "MC KINNEY" as "McKinney", "ISLE OF PALMS" as "Isle of Palms"."""
    words = re.sub(r"[A-Za-z]+", lambda m: m[0].capitalize(), re.sub(r"\bMC (?=[A-Z])", "MC", name(s)))
    words = re.sub(r"(?<=[A-Za-z]{2})'S\b", "'s", words)
    words = re.sub(r"\bMc([a-z])", lambda m: "Mc" + m[1].upper(), words)
    return re.sub(r"(?<=[A-Za-z] )(Of|The|In|And|On|At|By|For)(?= )", lambda m: m[1].lower(), words)


fields, offset = [], 0
while True:
    data = page(offset)
    if "error" in data:
        raise SystemExit(f"FAA query failed: {data['error']}")
    for f in data["features"]:
        a, g = f["attributes"], f.get("geometry")
        if not g:
            continue
        ident = (a["ICAO_ID"] or a["IDENT"] or "").strip()
        # Mexican strips in the data carry no state.
        if ident and a["STATE"]:
            fields.append([ident, name(a["NAME"]), city(a["SERVCITY"]), a["STATE"] or "",
                           round(g["y"], 4), round(g["x"], 4)])
    if not data.get("exceededTransferLimit"):
        break
    offset += PAGE
fields.sort(key=lambda f: f[0])
ids = [f[0] for f in fields]
assert len(ids) == len(set(ids)), "duplicate identifiers"
with open(OUT, "w") as out:
    json.dump({"version": 1, "source": "FAA US_Airport, public use, operational",
               "retrieved": datetime.date.today().isoformat(), "fields": fields}, out, separators=(",", ":"))
    out.write("\n")
print(f"homes.json: {len(fields)} fields")
