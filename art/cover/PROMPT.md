# 朔望月 · 衍时纪 · 封面档案

版本：v2（国风行楷版）｜定稿 2026-12-05｜已上线 2026-12-05
Toy id `41726542864384`｜线上封面 `https://i0.hdslb.com/bfs/static/toy/app/Evolsol/poster_78778.jpg`

## 文件清单

| 文件 | 用途 |
| --- | --- |
| `source_art_2k.png` | 即梦出的 2304×1728 无字主视觉（从它重出任何版本） |
| `cover_1200x900.png` | 成品封面母版 |
| `poster_upload.jpg` | 实际传给 Toy 的 JPG（q95，0.41MB） |
| `make_cover.py` | 去水印 → 缩放 → 压暗顶部 → 行楷标题 + 楷体引题 |

## 提示词（原样，可直接复用）

模型 `seedream_5.0_lite`｜4:3｜2K｜count 1｜画布 `bcd9db0f-288a-40c5-ad4e-78da4578127c`｜resource `359205c2-7847-49e9-b242-0c7d6859eb85`

```
Premium mobile game key art, 4:3 landscape, dark midnight navy and antique gold palette.
Center: three ornate fantasy playing cards fanned out, each with a distinct celestial symbol (sun, crescent moon, mountain),
glowing warm gold edges, subtle 24-solar-term circular glyphs and star dust around them.
Cinematic rim light, strong contrast, crisp detailed digital painting.
Keep the upper third clean and uncluttered with soft dark gradient as reserved space for a title.
No text, no letters, no numbers, no watermark, no logo.
```

## 文案与排版规格

| 元素 | 内容 | 字体 | 字号 | 位置 |
| --- | --- | --- | --- | --- |
| 引题 | 节 气 牌 组 · 小 丑 牌 式 闯 关（加空格拉开） | 华文楷体 `STKAITI.TTF` | 23 | 居中，y=122 |
| 主标题 | 衍时纪 · 朔望月（横排） | 华文行楷 `STXINGKA.TTF` | 80 | 居中，y=180 |

配色：标题 `#F7E0AD`，阴影 (4,7,15) α200，前置暖金高斯模糊（半径 14）；引题 `#CBB896`。
顶部 0–330px 叠一层 `(3,6,14)` 的渐变压暗（顶端 α205，指数 1.5 衰减），把原画里的节气徽记压到背景层。

## 复现

```bash
cd dsh_project/Evolsol/art/cover
python make_cover.py
```

## 已知坑

- **不要改 `toy-poster-1200x900.png`**：`_tools/pack_and_cover.py` 每次打包会无条件重画那个文件（程序生成的备用封面）。要换投稿封面，用本目录的 `poster_upload.jpg` 手动 `toy update --poster`，或者先改打包脚本的取图逻辑。
- **原画正中有一枚节气徽记正好压在标题下方**，副标横排会被它污染。试过克隆修补、矩形填色，都会留残弧或啃掉笔画。最后方案是：副标改到标题上方做引题，徽记只对标题做压暗处理，不做修补。
- 若一定要去掉徽记：必须**先抹图再叠字**，顺序反了会把标题笔画一起吃掉（threshold 会把金色笔画当亮环）。
- 文字都在安全区内（引题 110–134px、标题 140–220px），底部无字，动态页裁切不受影响。
