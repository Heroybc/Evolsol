# -*- coding: utf-8 -*-
"""把即梦生成的 chroma-key 卡框（青色拱窗）处理成运行时卡框素材。

输入：art/gothic/raw/frame_<season>_v2.png、raw/card_back.png（1664x2496）
输出：Evolsola/assets/frames/frame_<season>.png（240x360 RGBA，拱窗透明、圆章已抹平）
      Evolsola/assets/frames/card_back.jpg（240x360）
      art/gothic/frames_layout.json（每张框的拱窗/牌名/铭牌几何，同步到 card_view.gd）
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
RAW = HERE / "raw"
OUT = HERE.parent.parent / "Evolsola" / "assets" / "frames"
TW, TH = 240, 360
CORNER = 0.048

SEASONS = ["spring", "summer", "autumn", "winter", "festival"]

# 手工量得（占整张卡的比例）
#   name_cy：AI 绶带正面中线的 y；plate_*：底部数字/日期铭牌（压在被抹掉的圆章位置上）；
#   ring_*：AI 画的空心圆章（合成时抹平，给铭牌腾位置）
LAYOUT = {
    "spring":   {"name_cy": 0.699, "plate_cy": 0.862, "plate_h": 0.120, "plate_w": 0.64, "ring_cy": 0.860, "ring_r": 0.060},
    "summer":   {"name_cy": 0.722, "plate_cy": 0.878, "plate_h": 0.112, "plate_w": 0.60, "ring_cy": 0.893, "ring_r": 0.045},
    "autumn":   {"name_cy": 0.700, "plate_cy": 0.860, "plate_h": 0.116, "plate_w": 0.64, "ring_cy": 0.858, "ring_r": 0.056},
    "winter":   {"name_cy": 0.778, "plate_cy": 0.884, "plate_h": 0.104, "plate_w": 0.62, "ring_cy": 0.860, "ring_r": 0.050},
    "festival": {"name_cy": 0.776, "plate_cy": 0.870, "plate_h": 0.106, "plate_w": 0.60, "ring_cy": 0.859, "ring_r": 0.051},
}


def glass_mask(im: Image.Image) -> np.ndarray:
    """返回清理过的拱窗玻璃 mask（bool）：青色玻璃 + 窗内浅蓝反光。"""
    a = np.asarray(im.convert("RGB")).astype(np.int16)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    h, w = r.shape
    m = (b > 150) & (g > 150) & ((b - r) > 22) & ((g - r) > 8) & ((b - g) < 95)
    # 只在中央竖直带里找窗
    reg = np.zeros_like(m)
    reg[int(0.06 * h):int(0.86 * h), int(0.2 * w):int(0.8 * w)] = True
    m = m & reg
    # 丢掉每行过短的碎片（雪片/叶片反光），并去掉整行合计太薄的行
    keep = np.zeros_like(m)
    min_run = int(0.02 * w)
    min_total = int(0.03 * w)
    for y in range(h):
        row = m[y]
        if not row.any():
            continue
        idx = np.flatnonzero(np.diff(np.concatenate(([0], row.astype(np.int8), [0]))))
        runs = [(s, e) for s, e in zip(idx[::2], idx[1::2]) if e - s >= min_run]
        if sum(e - s for s, e in runs) < min_total:
            continue
        for s, e in runs:
            keep[y, s:e] = True
    return keep


def inpaint_ring(arr: np.ndarray, cy: float, r: float) -> np.ndarray:
    """把圆章（空心金环）用周围纸色扩散抹平。arr: HxWx3 float。"""
    h, w, _ = arr.shape
    yy, xx = np.mgrid[0:h, 0:w]
    mask = ((xx - w * 0.5) ** 2 + (yy - cy * h) ** 2) <= (r * h) ** 2
    out = arr.copy()
    # 初值：环外的纸色均值
    ring_px = arr[mask]
    out[mask] = ring_px.mean(axis=0)
    for _ in range(500):
        nb = (np.roll(out, 1, 0) + np.roll(out, -1, 0) + np.roll(out, 1, 1) + np.roll(out, -1, 1)) * 0.25
        out[mask] = nb[mask]
    return out


def process_frame(season: str) -> dict:
    src = RAW / f"frame_{season}_v2.png"
    im = Image.open(src).convert("RGB")
    w, h = im.size
    lay = dict(LAYOUT[season])
    gmask = glass_mask(im)
    ys, xs = np.where(gmask)
    art = [float(xs.min()) / w, float(ys.min()) / h, float(xs.max() + 1) / w, float(ys.max() + 1) / h]

    # 膨胀 5px 再缩小，抠洞略大于玻璃区，避免残留青边
    gi = Image.fromarray((gmask * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5))
    small = im.resize((TW, TH), Image.LANCZOS)
    arr = np.asarray(small).astype(np.float32)
    arr = inpaint_ring(arr, lay["ring_cy"], lay["ring_r"])
    m = np.asarray(gi.resize((TW, TH), Image.BILINEAR)).astype(np.float32) / 255.0
    alpha = np.clip(1.0 - m * 1.15, 0.0, 1.0)
    # 半透明边缘向纸色去青，避免描边残留青色
    paper = np.array([246.0, 238.0, 218.0], dtype=np.float32)
    arr = arr * (1.0 - m[..., None] * 0.85) + paper * (m[..., None] * 0.85)
    arr[m >= 0.85] = paper
    # 圆角：切出卡牌四角（半径 CORNER*W，与 card_view.gd 的底托圆角一致）
    ss = 4
    rm = Image.new("L", (TW * ss, TH * ss), 0)
    ImageDraw.Draw(rm).rounded_rectangle((0, 0, TW * ss - 1, TH * ss - 1), radius=int(TW * ss * CORNER), fill=255)
    alpha = alpha * (np.asarray(rm.resize((TW, TH), Image.LANCZOS)).astype(np.float32) / 255.0)
    rgba = np.dstack([np.clip(arr, 0, 255), np.clip(alpha, 0, 1) * 255.0]).astype(np.uint8)
    out = Image.fromarray(rgba, "RGBA")
    rgb = out.convert("RGB").filter(ImageFilter.UnsharpMask(radius=1.2, percent=55, threshold=2))
    out = Image.merge("RGBA", (*rgb.split(), out.getchannel("A")))
    OUT.mkdir(parents=True, exist_ok=True)
    dst = OUT / f"frame_{season}.png"
    out.save(dst, optimize=True)

    res = {k: lay[k] for k in ("name_cy", "plate_cy", "plate_h", "plate_w")}
    res["art"] = [round(v, 4) for v in art]
    res["px"] = dst.stat().st_size
    return res


def main() -> None:
    layout = {}
    for s in SEASONS:
        layout[s] = process_frame(s)
        print(s, layout[s])
    back = Image.open(RAW / "card_back.png").convert("RGB").resize((TW, TH), Image.LANCZOS)
    # 卡背圆角版（PNG，透明四角）
    rm = Image.new("L", (TW * 4, TH * 4), 0)
    ImageDraw.Draw(rm).rounded_rectangle((0, 0, TW * 4 - 1, TH * 4 - 1), radius=int(TW * 4 * CORNER), fill=255)
    bk = Image.merge("RGBA", (*back.split(), rm.resize((TW, TH), Image.LANCZOS)))
    bp = OUT / "card_back.png"
    bk.save(bp, optimize=True)
    (HERE / "frames_layout.json").write_text(json.dumps(layout, ensure_ascii=False, indent=1), encoding="utf-8")
    print("total", sum(v["px"] for v in layout.values()) // 1024, "KB + back", bp.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
