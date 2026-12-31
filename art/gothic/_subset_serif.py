# -*- coding: utf-8 -*-
"""给牌面（牌名/数字/日期）生成思源宋体子集：assets/fonts/NotoSerifSC-Card.woff2"""
import json
import os
from fontTools.ttLib import TTFont
from fontTools import subset
from fontTools.varLib import instancer

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
data = json.load(open(os.path.join(ROOT, "Evolsola", "data", "game_data.json"), encoding="utf-8"))
chars = set("0123456789·—★彩明暗")
for mk in data["decks"]:
    for c in data["decks"][mk]:
        for k in ("name", "sub", "subCn", "label"):
            for ch in str(c.get(k, "")):
                chars.add(ch)
for ch in "季节春夏秋冬节日牌堂":
    chars.add(ch)
print("chars:", len(chars), "".join(sorted(chars)))

src = TTFont("C:/Windows/Fonts/NotoSerifSC-VF.ttf")
src = instancer.instantiateVariableFont(src, {"wght": 650})
opts = subset.Options()
opts.flavor = "woff2"
opts.layout_features = ["*"]
opts.name_IDs = ["*"]
opts.name_languages = ["*"]
opts.notdef_outline = True
ss = subset.Subsetter(opts)
ss.populate(unicodes={ord(c) for c in chars})
ss.subset(src)
src.flavor = "woff2"
out = os.path.join(ROOT, "Evolsola", "assets", "fonts", "NotoSerifSC-Card.woff2")
src.save(out)
chk = TTFont(out)
cm = set()
for t in chk["cmap"].tables:
    cm |= set(t.cmap.keys())
missing = [c for c in chars if ord(c) not in cm]
print("glyphs:", len(chk.getGlyphOrder()), "missing:", "".join(sorted(missing)), "size:", os.path.getsize(out))
