# -*- coding: utf-8 -*-
"""把 art/gothic/raw/*.png（即梦 Seedream 5.0 Lite 2K 原图）处理成工程素材。

用法：python art/gothic/apply.py [cards|comic|hero|icon|all]
"""
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RAW = os.path.join(ROOT, "art", "gothic", "raw")
A = os.path.join(ROOT, "Evolsola", "assets")


def fit(path, size, bg=(245, 239, 226)):
    im = Image.open(path).convert("RGB")
    tw, th = size
    if im.size == (tw, th):
        return im
    sx, sy = tw / im.width, th / im.height
    s = max(sx, sy)  # cover：裁掉多余部分，不留白边
    nw, nh = int(round(im.width * s)), int(round(im.height * s))
    im = im.resize((nw, nh), Image.LANCZOS)
    x0 = (nw - tw) // 2
    y0 = (nh - th) // 2
    return im.crop((x0, y0, x0 + tw, y0 + th))


def cards():
    for i in range(1, 37):
        src = os.path.join(RAW, "card_c%02d.png" % i)
        out = os.path.join(A, "cards", "c%02d.jpg" % i)
        fit(src, (320, 320)).save(out, quality=88, optimize=True, progressive=True)
    print("cards: 36 ->", os.path.join(A, "cards"))


def comic():
    for i in range(1, 5):
        src = os.path.join(RAW, "comic_p%d.png" % i)
        out = os.path.join(A, "comic", "p%d.jpg" % i)
        fit(src, (1280, 720)).save(out, quality=86, optimize=True, progressive=True)
    print("comic: 4 ->", os.path.join(A, "comic"))


def hero():
    src = os.path.join(RAW, "hero.png")
    out = os.path.join(A, "menu-hero.jpg")
    fit(src, (1600, 640)).save(out, quality=88, optimize=True, progressive=True)
    print("hero ->", out)


def icon():
    src = os.path.join(RAW, "icon.png")
    im = Image.open(src).convert("RGB")
    side = min(im.size)
    x0 = (im.width - side) // 2
    y0 = (im.height - side) // 2
    im = im.crop((x0, y0, x0 + side, y0 + side)).resize((180, 180), Image.LANCZOS).convert("RGBA")
    # 与旧图标一致：圆角（半径约 30/180），外部透明
    ss = 4
    m = Image.new("L", (180 * ss, 180 * ss), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, 180 * ss - 1, 180 * ss - 1], radius=30 * ss, fill=255)
    m = m.resize((180, 180), Image.LANCZOS)
    im.putalpha(m)
    out = os.path.join(A, "icon_small.png")
    im.save(out, optimize=True)
    print("icon ->", out)


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else "all"
    if what in ("cards", "all"):
        cards()
    if what in ("comic", "all"):
        comic()
    if what in ("hero", "all"):
        hero()
    if what in ("icon", "all"):
        icon()


if __name__ == "__main__":
    main()
