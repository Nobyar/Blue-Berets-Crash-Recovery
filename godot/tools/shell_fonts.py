#!/usr/bin/env python3
"""Puts the loading screen's typeface inside web/shell.html, so the page asks for no extra file while the game loads.
Barlow Condensed (SIL Open Font License, Copyright 2017 The Barlow Project Authors), cut down to Latin letters.
  pip install fonttools brotli; python3 tools/shell_fonts.py <folder with BarlowCondensed-*.ttf>"""
import base64, io, os, re, sys
from fontTools import subset
from fontTools.ttLib import TTFont

here = os.path.dirname(os.path.abspath(__file__))
shell = os.path.join(here, "..", "web", "shell.html")
css = []
for name, weight in (("Medium", 500), ("Bold", 700)):
    f = TTFont(os.path.join(sys.argv[1], "BarlowCondensed-%s.ttf" % name))
    o = subset.Options(); o.layout_features = ["kern", "liga"]; o.hinting = False
    s = subset.Subsetter(o)
    s.populate(unicodes=list(range(0x20, 0x7F)) + list(range(0xA0, 0x100)) + [0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D, 0x2026, 0x203A])
    s.subset(f); f.flavor = "woff2"
    b = io.BytesIO(); f.save(b)
    css.append("@font-face { font-family: 'BB'; font-weight: %d; font-display: swap; src: url(data:font/woff2;base64,%s) format('woff2'); }"
               % (weight, base64.b64encode(b.getvalue()).decode()))
    print(name, len(b.getvalue()), "bytes")
t = open(shell, encoding="utf-8").read()
block = "/* fonts: written by tools/shell_fonts.py */\n" + "\n".join(css) + "\n/* end fonts */\n"
if "/* fonts:" in t:
    t = re.sub(r"/\* fonts:.*?/\* end fonts \*/\n", lambda m: block, t, flags=re.S)
else:
    t = t.replace("<style>\n", "<style>\n" + block, 1)
open(shell, "w", encoding="utf-8").write(t)
