# -*- coding: utf-8 -*-
import glob, os
from fontTools.ttLib import TTFont
from fontTools import subset
from fontTools.varLib import instancer

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
old_path = os.path.join(ROOT, 'Evolsola', 'assets', 'fonts', 'NotoSansSC-Subset.woff2')
old = TTFont(old_path)
oldcm = set()
for t in old['cmap'].tables:
    oldcm |= set(t.cmap.keys())

chars = set()
srcs = glob.glob(os.path.join(ROOT, 'Evolsola', 'scripts', '**', '*.gd'), recursive=True)
srcs += glob.glob(os.path.join(ROOT, 'Evolsola', 'data', '*.json'))
srcs.append(os.path.join(ROOT, 'Evolsola', 'project.godot'))
for p in srcs:
    try:
        s = open(p, encoding='utf-8').read()
    except Exception:
        continue
    for ch in s:
        if ord(ch) >= 0x20:
            chars.add(ch)
uni = set(oldcm) | {ord(c) for c in chars}

src = TTFont('C:/Windows/Fonts/NotoSansSC-VF.ttf')
if 'fvar' in src:
    print('axes:', [(a.axisTag, a.minValue, a.defaultValue, a.maxValue) for a in src['fvar'].axes])
print('old weight:', old['OS/2'].usWeightClass, 'src default weight:', src['OS/2'].usWeightClass)
if 'fvar' in src:
    src = instancer.instantiateVariableFont(src, {'wght': 400})
opts = subset.Options()
opts.flavor = 'woff2'
opts.layout_features = ['*']
opts.name_IDs = ['*']
opts.name_languages = ['*']
opts.notdef_outline = True
ss = subset.Subsetter(opts)
ss.populate(unicodes=uni)
ss.subset(src)
src.flavor = 'woff2'
out_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), '_subset_tmp.woff2')
src.save(out_path)
chk = TTFont(out_path)
cm = set()
for t in chk['cmap'].tables:
    cm |= set(t.cmap.keys())
missing = [c for c in chars if ord(c) not in cm]
print('new glyphs:', len(chk.getGlyphOrder()), 'cmap:', len(cm), 'missing:', ''.join(sorted(missing)))
print('old size:', os.path.getsize(old_path), 'new size:', os.path.getsize(out_path))
