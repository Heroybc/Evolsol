# -*- coding: utf-8 -*-
"""朔望月·衍时纪 封面 v2：修补水印 + 国风横排标题"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import random

BASE = Path(__file__).resolve().parent
SRC = BASE / "source_art_2k.png"
OUT = BASE / "cover_1200x900.png"

TITLE_FONT = "C:/Windows/Fonts/STXINGKA.TTF"   # 华文行楷
SUB_FONT = "C:/Windows/Fonts/STKAITI.TTF"      # 华文楷体


def inpaint(im, box, lx, rx, seed=11):
    px = im.load()
    x0, y0, x1, y1 = box
    rand = random.Random(seed)
    for y in range(y0, y1):
        lc, rc = px[lx, y], px[rx, y]
        for x in range(x0, x1):
            t = (x - x0) / float(x1 - x0)
            t = t * t * (3 - 2 * t)
            n = rand.gauss(0, 1.8)
            px[x, y] = tuple(max(0, min(255, int(lc[i] * (1 - t) + rc[i] * t + n))) for i in range(3))
    region = im.crop((x0 - 26, y0 - 26, x1 + 26, y1 + 26)).filter(ImageFilter.GaussianBlur(2.2))
    mask = Image.new("L", region.size, 0)
    ImageDraw.Draw(mask).rectangle([26, 26, region.size[0] - 26, region.size[1] - 26], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(12))
    im.paste(region, (x0 - 26, y0 - 26), mask)
    return im



def inpaint_circle(im, cx, cy, r, seed=5):
    """把画面里挡住文字的圆形徽记抹成背景，边缘羽化。"""
    px = im.load()
    rand = random.Random(seed)
    box = (cx - r, cy - r, cx + r, cy + r)
    # 用外圈像素的中位数作底色
    samples = []
    for a in range(0, 360, 6):
        import math
        x = int(cx + (r + 14) * math.cos(math.radians(a)))
        y = int(cy + (r + 14) * math.sin(math.radians(a)))
        samples.append(px[x, y])
    base = tuple(sorted(s[i] for s in samples)[len(samples) // 2] for i in range(3))
    for y in range(box[1], box[3]):
        for x in range(box[0], box[2]):
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
            if d <= r:
                n = rand.gauss(0, 2.0)
                px[x, y] = tuple(max(0, min(255, int(base[i] + n))) for i in range(3))
    region = im.crop((box[0] - 18, box[1] - 18, box[2] + 18, box[3] + 18)).filter(ImageFilter.GaussianBlur(2.5))
    mask = Image.new("L", region.size, 0)
    ImageDraw.Draw(mask).ellipse([18, 18, region.size[0] - 18, region.size[1] - 18], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(10))
    im.paste(region, (box[0] - 18, box[1] - 18), mask)
    return im






def kill_ring(im, region, thr=235, grow=7):
    """只抹掉指定区域内的亮色细线（徽记圆环），用同行天空的中位色填充。"""
    from PIL import ImageFilter as IF
    px = im.load()
    x0, y0, x1, y1 = region
    mask = Image.new("L", im.size, 0)
    md = ImageDraw.Draw(mask)
    for y in range(y0, y1):
        for x in range(x0, x1):
            r, g, b = px[x, y]
            if r + g + b > thr:
                md.point((x, y), fill=255)
    mask = mask.filter(IF.MaxFilter(grow * 2 + 1)).filter(IF.GaussianBlur(3))

    patch = im.copy()
    pp = patch.load()
    clean = [(24, 198), (1002, 1176)]
    rand = random.Random(21)
    for y in range(y0 - grow, y1 + grow):
        vals = [[], [], []]
        for a, b in clean:
            for x in range(a, b, 2):
                c = px[x, y]
                for i in range(3):
                    vals[i].append(c[i])
        base = [sorted(v)[len(v) // 2] for v in vals]
        for x in range(x0 - grow, x1 + grow):
            n = rand.gauss(0, 1.5)
            pp[x, y] = tuple(max(0, min(255, int(base[i] + n))) for i in range(3))
    im.paste(patch, (0, 0), mask)
    return im


def fill_rect(im, box):
    """用同行干净天空的中位色填一块矩形，抹掉挡在标题后的徽记，边缘羽化。"""
    px = im.load()
    x0, y0, x1, y1 = box
    rand = random.Random(3)
    layer = im.copy()
    lp = layer.load()
    clean = [(24, 198), (1002, 1176)]
    for y in range(y0, y1):
        vals = [[], [], []]
        for a, b in clean:
            for x in range(a, b, 2):
                c = px[x, y]
                for i in range(3):
                    vals[i].append(c[i])
        base = [sorted(v)[len(v) // 2] for v in vals]
        for x in range(x0, x1):
            n = rand.gauss(0, 1.6)
            lp[x, y] = tuple(max(0, min(255, int(base[i] + n))) for i in range(3))
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).rectangle([x0, y0, x1, y1], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(6))
    im.paste(layer, (0, 0), mask)
    return im


def clear_badge_auto(im, region):
    """在 region 内用连通域找出那个圆形徽记，再按行中位色填充。"""
    px = im.load()
    x0, y0, x1, y1 = region
    W, H = x1 - x0, y1 - y0
    mask = [[False] * W for _ in range(H)]
    for j in range(H):
        for i in range(W):
            r, g, b = px[x0 + i, y0 + j]
            mask[j][i] = (r + g + b) > 300
    seen = [[False] * W for _ in range(H)]
    best = None
    for j in range(H):
        for i in range(W):
            if not mask[j][i] or seen[j][i]:
                continue
            stack = [(i, j)]
            seen[j][i] = True
            comp = []
            while stack:
                a, b = stack.pop()
                comp.append((a, b))
                for da, db in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    na, nb = a + da, b + db
                    if 0 <= na < W and 0 <= nb < H and mask[nb][na] and not seen[nb][na]:
                        seen[nb][na] = True
                        stack.append((na, nb))
            xs = [c[0] for c in comp]
            ys = [c[1] for c in comp]
            w, h = max(xs) - min(xs), max(ys) - min(ys)
            if 28 <= w <= 90 and 28 <= h <= 90 and abs(w - h) <= 18 and len(comp) >= 60:
                cxr = (min(xs) + max(xs)) / 2 + x0
                cyr = (min(ys) + max(ys)) / 2 + y0
                d = abs(cxr - (x0 + W / 2)) + abs(cyr - (y0 + H / 2))
                if best is None or d < best[0]:
                    best = (d, int(cxr), int(cyr), max(w, h) // 2 + 5)
    if not best:
        print("badge not found")
        return im
    print("badge at", best[1], best[2], "r", best[3])
    return clear_badge(im, best[1], best[2], best[3])


def clear_badge(im, cx, cy, r):
    """按行取左右干净天空的中位色填充，去掉挡住文字的圆形徽记。"""
    px = im.load()
    W, H = im.size
    rand = random.Random(9)
    x0, x1 = cx - r - 4, cx + r + 4
    y0, y1 = cy - r - 4, cy + r + 4
    clean = [(26, 200), (1000, 1174)]
    layer = im.copy()
    lp = layer.load()
    for y in range(y0, y1):
        vals = [[], [], []]
        for a, b in clean:
            for x in range(a, b, 2):
                c = px[x, y]
                for i in range(3):
                    vals[i].append(c[i])
        base = [sorted(v)[len(v) // 2] for v in vals]
        for x in range(x0, x1):
            n = rand.gauss(0, 2.0)
            lp[x, y] = tuple(max(0, min(255, int(base[i] + n))) for i in range(3))
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(7))
    im.paste(layer, (0, 0), mask)
    return im


def main():
    im = Image.open(SRC).convert("RGB")
    # 2304x1728 -> 裁成 2000x1500（正好 4:3），水印与右下角一并去掉
    im = im.crop((152, 0, 2152, 1500)).resize((1200, 900), Image.LANCZOS)
    im = kill_ring(im, (560, 148, 700, 246))   # 先抹掉挡标题的徽记，再叠字

    # 顶部压暗，给标题腾出干净的夜空
    top = Image.new("RGBA", (1200, 900), (0, 0, 0, 0))
    td = ImageDraw.Draw(top)
    for i in range(330):
        a = int(205 * (1 - i / 330.0) ** 1.5)
        td.line([(0, i), (1200, i)], fill=(3, 6, 14, a))
    im = Image.alpha_composite(im.convert("RGBA"), top).convert("RGB")
    d = ImageDraw.Draw(im, "RGBA")

    gold = (247, 224, 173, 255)
    shadow = (4, 7, 15, 200)

    # 主标题：行楷，暖金，轻微发光
    title = "衍时纪 · 朔望月"
    ft = ImageFont.truetype(TITLE_FONT, 80)
    glow = Image.new("RGBA", (1200, 900), (0, 0, 0, 0))
    ImageDraw.Draw(glow).text((600, 180), title, font=ft, fill=(255, 206, 128, 110), anchor="mm")
    glow = glow.filter(ImageFilter.GaussianBlur(14))
    im = Image.alpha_composite(im.convert("RGBA"), glow).convert("RGB")
    d = ImageDraw.Draw(im, "RGBA")
    d.text((603, 183), title, font=ft, fill=shadow, anchor="mm")
    d.text((600, 180), title, font=ft, fill=gold, anchor="mm")

    # 标题上方的小引题：说明品类，不抢主标题
    fk = ImageFont.truetype(SUB_FONT, 23)
    kicker = "节 气 牌 组 · 小 丑 牌 式 闯 关"
    d.text((600, 122), kicker, font=fk, fill=(203, 184, 150, 225), anchor="mm",
           stroke_width=1, stroke_fill=(4, 7, 15, 170))

    im.save(OUT)
    print("saved", OUT, im.size)


if __name__ == "__main__":
    main()
