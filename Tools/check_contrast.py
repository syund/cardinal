#!/usr/bin/env python3
# Copyright (c) 2026 Samuel Yund.
# This Source Code Form is subject to the terms of the Mozilla Public License,
# v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
# license was not distributed with this file, see the LICENSE file at
# https://github.com/syund/cardinal.

"""WCAG contrast for every theme palette in App/Theme/Theme.swift.
Standard palettes: text tokens need 4.5:1 on background and card; `outline` and the medal colors
(non-text marks) need 3:1 on card.
Increased-contrast palettes (`increasedContrastPalette`): text 7:1, marks 4.5:1, `hairline` 3:1.
Usage: Tools/check_contrast.py [path/to/Theme.swift]   Exits 1 on any failure."""
import re,sys
import os
src=open(sys.argv[1] if len(sys.argv)>1 else os.path.join(os.path.dirname(__file__),'..','App','Theme','Theme.swift')).read()
def lum(h):
    c=[(h>>s&255)/255 for s in (16,8,0)]
    c=[x/12.92 if x<=0.04045 else ((x+0.055)/1.055)**2.4 for x in c]
    return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2]
def cr(a,b):
    la,lb=sorted([lum(a),lum(b)],reverse=True); return (la+.05)/(lb+.05)
standard,increased=src.split('var increasedContrastPalette')
blocks=[(n,b,False) for n,b in re.findall(r'case \.(\w+):\s*Palette\((.*?)\)\n',standard,re.S)]
blocks+=[(n,b,True) for n,b in re.findall(r'case \.(\w+):\s*Palette\((.*?)\)\n',increased,re.S)]
if len(blocks)!=8: sys.exit(f"expected 4 standard and 4 increased-contrast palettes, found {len(blocks)}")
fail=0
for name,body,hi in blocks:
    t={k:(0xFFFFFF if v=='.white' else int(v[11:],16)) for k,v in re.findall(r'(\w+): (\.white|Color\(hex: 0x[0-9A-F]+)',body)}
    print(name+(' (increased contrast)' if hi else ''))
    # text tokens need 4.5 (body), control/outline tokens need 3.0 (WCAG 1.4.11); more with Increase Contrast
    text,mark=(7.0,4.5) if hi else (4.5,3.0)
    checks=[(k,s,text) for k in('ink','inkSecondary','accent','secondary','warning','error') for s in('background','card') if k in t]
    checks+=[('onAccent','accent',text)]+[(k,'card',mark) for k in('outline','bronze','silver','gold') if k in t]
    if hi: checks+=[('hairline','card',3.0)]
    for k,s,need in checks:
        r=cr(t[k],t[s]); ok=r>=need; fail+=not ok
        print(f"  {k:12} on {s:10} {r:5.2f} {'ok' if ok else 'FAIL <'+str(need)}")
sys.exit(1 if fail else 0)
