# 卡牌插画档案 · 36 张（24 节气 + 12 节日）

定稿 2026-12-05｜画风：**剪纸叠层（Flat layered paper-cut）**｜全部 2048×2048 PNG

## 目录

| 路径 | 内容 |
| --- | --- |
| `final/01_立春.png … 36_除夕.png` | **成品 36 张**，序号与 `assets/data.js` 的 `DECKS.mode1` 顺序一致 |
| `raw/` | 第一轮 36 张（锚点泄漏，多数作废，留档） |
| `raw_v2/` | 第二轮 17 张重做 |
| `raw_v3/` | 第三轮 4 张重做（立春/清明/芒种/大寒） |
| `manifest.js` | 题材清单 + 四季配色 + 提示词拼装（`buildPrompt`） |
| `gen_nodes.js` | 批量建节点脚本 |
| `overview_final.jpg` | 6×6 成品总览 |
| `real_size_all.jpg` | 套进 92×134 真实牌面的 1:1 验收图 |

## 生成配方（复现用）

- 模型 `seedream_5.0_lite`｜`--mode i2i`｜`--ratio 1:1`｜`--resolution 2K`｜`--count 1`｜**0 积分**
- 风格锚点 `--ref node:node_nzv3mm5te1`（立夏樱桃，单主体、无地面无远山）
- 画布 `a3f2e73e-704e-46d6-b922-2a6682828a8c`（四象灵感 美术）

提示词模板：

```
Flat layered paper-cut illustration, square 1:1. <题材主体>. <季节底色>. Limited flat palette: <四季配色>.
Stacked flat paper cutouts, each layer a solid flat color with a soft subtle shadow separating it from
the layer below. The subject is large and fills about two thirds of the frame, placed exactly in the
center with equal margin on all four sides. Only two or three simple bold silhouettes, no extra
decoration. No ground strip, no rolling hills, no distant mountains, no horizon line, no landscape
background. No gradients, no paper texture, no outlines, no fine detail. No text, no letters, no numbers,
no watermark, no logo, no border, no frame.
```

四季配色（对齐 `styles.css` 的牌面色边）：

| 季 | 底色 | 配色 | 对应 CSS |
| --- | --- | --- | --- |
| 春 | pale cream | sage green / cream / warm yellow / deep teal | `.card.s-spring` `#4e9463` |
| 夏 | pale warm pink-cream | brick red / coral / deep green / cream | `.card.s-summer` `#c96a4e` |
| 秋 | pale warm yellow-cream | golden amber / rust orange / deep brown / cream | `.card.s-autumn` `#c99a3a` |
| 冬 | pale cool blue-white | slate blue / ice blue / deep navy / cream | `.card.s-winter` `#5a82ab` |
| 节日 | pale warm gold-cream | gold / vermilion red / cream / deep teal | `.card.festival` `#d9b95f` |

## 36 张题材

| # | 卡名 | 主体 | # | 卡名 | 主体 |
| --- | --- | --- | --- | --- | --- |
| 01 | 立春 | 燕子 + 迎春花 | 19 | 立冬 | 枯枝 + 鸟巢 |
| 02 | 雨水 | 油纸伞 + 雨滴 | 20 | 小雪 | 枯枝 + 雪花 |
| 03 | 惊蛰 | 闪电 + 破土嫩芽 | 21 | 大雪 | 雪压松枝 |
| 04 | 春分 | 竖蛋 + 半日半月 | 22 | 冬至 | 饺子 + 梅花 |
| 05 | 清明 | 纸鸢 + 柳枝 | 23 | 小寒 | 腊梅 + 冰凌 |
| 06 | 谷雨 | 牡丹 + 雨滴 | 24 | 大寒 | 雪松 |
| 07 | 立夏 | 樱桃枝 | 25 | 春节 | 红灯笼 + 鞭炮 |
| 08 | 小满 | 麦穗 | 26 | 元宵 | 花灯 + 汤圆 |
| 09 | 芒种 | 交叉麦穗 | 27 | 社日 | 酒坛 + 谷穗 |
| 10 | 夏至 | 太阳 + 荷叶 | 28 | 上巳 | 流水 + 酒杯 |
| 11 | 小暑 | 竹叶 + 萤火虫 | 29 | 端午 | 粽子 + 艾草 |
| 12 | 大暑 | 荷花 + 莲蓬 | 30 | 七夕 | 双喜鹊 + 星带 |
| 13 | 立秋 | 梧桐落叶 | 31 | 中元 | 莲花河灯 |
| 14 | 处暑 | 稻穗 | 32 | 中秋 | 满月 + 玉兔 |
| 15 | 白露 | 芦苇 + 露珠 | 33 | 重阳 | 菊花 + 山 |
| 16 | 秋分 | 桂花 + 圆月 | 34 | 下元 | 水灯 |
| 17 | 寒露 | 菊花 | 35 | 腊八 | 腊八粥 + 蒜 |
| 18 | 霜降 | 枝头柿子 | 36 | 除夕 | 蜡烛 + 窗花 |

## 踩过的坑

1. **锚点内容泄漏**（最严重）：第一轮用「立春·画风B」当锚点，它自带的远山带被带进 16 张卡，主体被挤小，28 上巳甚至整张画成立春的燕子。**锚点必须选单主体、无地面无远山、留白充足的图**，并把 `No ground strip, no rolling hills, no distant mountains, no horizon line, no landscape background` 写进提示词。
2. **t2i 不接受图片引用**：服务端报 `t2i accepts only Text canvas references`，尽管 `model ls` 里 t2i 的 references 写着 max 14。锁画风只能走 i2i。
3. **纯 t2i 会跑偏**：背景变满铺色块、变成扁平海报而非剪纸叠层。必须 i2i + 锚点。
4. **单批上限 20 个 node-id**（`node quote` / `node run` 都是），36 张分 2 批。
5. **`resource download --output` 的目录必须先存在**，否则报 `The download output directory is unavailable`；目标文件已存在会报 `code 7 The download destination already exists`。
6. **构图约束要写死**：`The subject is large and fills about two thirds of the frame, placed exactly in the center with equal margin on all four sides`，否则主体会飘到角落。
7. **`node quote` 超过服务端阈值会返回 `confirmationRequired: true`**（36 张 × 5.5 的 216 分就触发了），必须停下让用户批准；用 5.0lite 时为 0 分、`false`，可直接跑。

## 积分

- 早期画风测试 3 张 + 试点 6 张用 `seedream_5.5`，共花 **54 积分**。
- 正式 36 张 + 两轮重做 21 张全部用 `seedream_5.0_lite` i2i，**0 积分**。
- 账号 732 积分，剩余 678。
