# -*- coding: utf-8 -*-
"""合成封面 1200x900：哥特手绘主视觉（即梦生成）+ 金色标题《衍时纪 · 朔望新章》。

用法：python tools/make_poster.py [out.jpg]
底图：../art/gothic/raw/poster.png（即梦 Seedream 5.0 Lite 原图，4:3，无文字）。
"""
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 1200, 900
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "poster_1200x900.jpg")
ART = os.path.join(ROOT, "..", "art", "gothic", "raw", "poster.png")

F_TITLE = "C:/Windows/Fonts/NotoSerifSC-VF.ttf"
F_KAI = "C:/Windows/Fonts/STKAITI.TTF"
F_SANS = "C:/Windows/Fonts/NotoSansSC-VF.ttf"

GOLD_HI = (246, 226, 164)
GOLD = (233, 205, 130)
GOLD_DEEP = (201, 162, 75)


def font(path, size):
    return ImageFont.truetype(path, size)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def vgrad(w, h, stops):
    img = Image.new("RGB", (1, h))
    px = img.load()
    for y in range(h):
        t = y / max(1, h - 1)
        for i in range(len(stops) - 1):
            p0, c0 = stops[i]
            p1, c1 = stops[i + 1]
            if p0 <= t <= p1:
                px[0, y] = lerp(c0, c1, (t - p0) / max(1e-6, p1 - p0))
                break
    return img.resize((w, h))


def gold_text(text, fnt, tracking=0):
    """返回 (金色渐变文字 RGBA 图, 外发光层, 暗影层, 尺寸)。"""
    pad = 40
    tmp = Image.new("RGBA", (10, 10))
    d = ImageDraw.Draw(tmp)
    if tracking == 0:
        bb = d.textbbox((0, 0), text, font=fnt)
        tw, th = bb[2] - bb[0], bb[3] - bb[1]
        w, h = tw + pad * 2, th + pad * 2
        mask = Image.new("L", (w, h), 0)
        ImageDraw.Draw(mask).text((pad - bb[0], pad - bb[1]), text, font=fnt, fill=255)
    else:
        widths = [d.textlength(ch, font=fnt) for ch in text]
        bb = d.textbbox((0, 0), text, font=fnt)
        th = bb[3] - bb[1]
        tw = int(sum(widths) + tracking * (len(text) - 1))
        w, h = tw + pad * 2, th + pad * 2
        mask = Image.new("L", (w, h), 0)
        md = ImageDraw.Draw(mask)
        cx = pad
        for ch, cw in zip(text, widths):
            md.text((cx, pad - bb[1]), ch, font=fnt, fill=255)
            cx += cw + tracking
    top = pad
    bot = h - pad
    col = Image.new("RGB", (1, h))
    cpx = col.load()
    for yy in range(h):
        t = min(1.0, max(0.0, (yy - top) / max(1, bot - top)))
        cpx[0, yy] = lerp((255, 246, 214), GOLD_DEEP, t)
    grad = col.resize((w, h))
    face = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    face.paste(grad, (0, 0), mask)
    glow_mask = mask.filter(ImageFilter.GaussianBlur(12))
    glow_col = Image.new("RGBA", (w, h), (255, 205, 110, 0))
    glow_col.putalpha(glow_mask.point(lambda v: int(v * 0.6)))
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sm = mask.filter(ImageFilter.GaussianBlur(5)).point(lambda v: int(v * 0.8))
    shadow.paste((0, 0, 0, 255), (3, 5), sm)
    return face, glow_col, shadow, (w, h)


def main():
    random.seed(11)
    base = vgrad(W, H, [
        (0.0, (6, 11, 26)),
        (0.30, (12, 22, 46)),
        (0.62, (13, 24, 46)),
        (1.0, (5, 8, 18)),
    ]).convert("RGBA")
    # 星点（顶栏夜空）
    stars = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(stars)
    for _ in range(240):
        x = random.randint(0, W - 1)
        y = random.randint(0, int(H * 0.8))
        r = random.choice([0.6, 0.6, 0.8, 1.0, 1.4])
        a = random.randint(50, 180)
        sd.ellipse([x - r, y - r, x + r, y + r], fill=(236, 226, 198, a))
    base = Image.alpha_composite(base, stars)

    # 主视觉插画：裁掉即梦原图的米色纸边，铺满宽度；上下羽化融进夜空
    art = Image.open(ART).convert("RGB")
    tw, th = art.size
    m = int(tw * 0.035)
    AW, AH, AX, AY = W, H, 0, 0
    art = art.crop((m, m, tw - m, th - m)).resize((AW, AH), Image.LANCZOS).convert("RGBA")
    mask = Image.new("L", (AW, AH), 255)
    mpx = mask.load()
    top_f, bot_f, side_f = 150, 130, 0
    for yy in range(AH):
        ay = 1.0
        if yy < top_f:
            ay = (yy / top_f) ** 1.4
        if yy > AH - bot_f:
            ay = min(ay, ((AH - yy) / bot_f) ** 1.3)
        for xx in range(AW):
            ax = 1.0
            if xx < side_f:
                ax = (xx / side_f) ** 1.3
            if xx > AW - side_f:
                ax = min(ax, ((AW - xx) / side_f) ** 1.3)
            mpx[xx, yy] = int(255 * ay * ax)
    art.putalpha(mask)
    base.alpha_composite(art, (AX, AY))

    # 顶部暗幕（保证标题可读）+ 底部暗幕（卖点文字）
    veil = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    vd = ImageDraw.Draw(veil)
    for yy in range(0, 236):
        t = 1.0 - yy / 236.0
        vd.line([(0, yy), (W, yy)], fill=(4, 8, 18, int(232 * (t ** 0.85))))
    for yy in range(666, H):
        if yy < 744:
            t = (yy - 666) / 78.0
            a = int(214 * (t ** 1.4))
        else:
            a = 214
        vd.line([(0, yy), (W, yy)], fill=(4, 7, 14, a))
    base = Image.alpha_composite(base, veil)

    # 标题
    f_title = ImageFont.truetype(F_TITLE, 84)
    try:
        f_title.set_variation_by_name("Bold")
    except Exception:
        pass
    face, tglow, tshadow, (tw2, th2) = gold_text("衍时纪 · 朔望新章", f_title, tracking=6)
    tx = (W - tw2) // 2
    ty = 24
    for layer in (tglow, tshadow, face):
        tmp = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        tmp.paste(layer, (tx, ty))
        base = Image.alpha_composite(base, tmp)

    d = ImageDraw.Draw(base)
    # 底部三段文字（都在暗幕上）：副标 + 卖点两行
    f_sub = font(F_KAI, 27)
    f_p1 = font(F_KAI, 27)
    f_p2 = font(F_SANS, 20)
    sub = "二十四节气与十二节日 · 三十六张牌"
    p1 = "朔比形 · 望比和　｜　同批数字，多重牌型同时成立"
    p2 = "经典 / 进阶 / 无尽 三模式　·　每日挑战　·　手机竖横屏适配"
    d.text((W / 2 + 1, 770 + 2), sub, font=f_sub, fill=(0, 0, 0, 235), anchor="mm")
    d.text((W / 2, 770), sub, font=f_sub, fill=(240, 224, 178, 250), anchor="mm")
    # 金线 + 菱形（副标与卖点之间）
    y0 = 794
    for x0, x1 in [(W // 2 - 250, W // 2 - 22), (W // 2 + 22, W // 2 + 250)]:
        d.line([(x0, y0), (x1, y0)], fill=(226, 190, 110, 150), width=2)
    d.polygon([(W // 2, y0 - 6), (W // 2 + 6, y0), (W // 2, y0 + 6), (W // 2 - 6, y0)], outline=(240, 213, 138, 235))
    d.text((W / 2 + 1, 826 + 2), p1, font=f_p1, fill=(0, 0, 0, 235), anchor="mm")
    d.text((W / 2, 826), p1, font=f_p1, fill=(240, 223, 176, 250), anchor="mm")
    d.text((W / 2 + 1, 864 + 1), p2, font=f_p2, fill=(0, 0, 0, 235), anchor="mm")
    d.text((W / 2, 864), p2, font=f_p2, fill=(212, 200, 172, 240), anchor="mm")

    # 内金框 + 外深蓝框
    pad = 14
    d.rectangle([pad, pad, W - pad - 1, H - pad - 1], outline=(216, 184, 106, 96), width=2)
    d.rectangle([2, 2, W - 3, H - 3], outline=(34, 44, 74, 255), width=4)

    out = base.convert("RGB")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    out.save(OUT, quality=92, optimize=True)
    print("poster ->", OUT, out.size, os.path.getsize(OUT), "bytes")


if __name__ == "__main__":
    main()
