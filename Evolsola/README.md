# Evolsola — 《衍时纪 · 朔望新章》Godot 4 版

`Evolsol`（HTML 原版）的 Godot 4.8 移植版：同一套牌库、规则、AI 与确定性随机源，重做了界面与输入，
面向桌面浏览器与手机竖屏 / 横屏，并在宿主带顶部悬浮框（B 站 Toy 等）时自动让出安全区。

## 发布

- **新版（本工程，Godot）**：B 站 Toy「衍时纪 · 朔望新章」id `72031521497088`，slug `yanshiji-shuowang`
  → <https://www.bilibili.com/toy/yanshiji-shuowang/index.html>
- **旧版（HTML 原版）**：B 站 Toy「朔望月-衍时纪-节气-节日-博弈-卡牌-小丑牌闯关」id `41726542864384`，slug `Evolsol`
  → <https://www.bilibili.com/toy/Evolsol/index.html>
- 封面海报 `poster_1200x900.jpg` 由 `tools/make_poster.py` 以 `art/gothic/raw/poster.png` 合成；图标 `assets/icon_small.png`。

## 运行

```bash
# 直接运行（编辑器版 Godot 4.8）
godot --path Evolsola

# 或打开已导出的 Web 包（任意静态服务器）
python -m http.server 8793 --directory Evolsola/build/web
# → http://127.0.0.1:8793/index.html
```

三个模式全部开放：**经典 · 朔望月**（单挑地猴）、**进阶 · 朔望月**（三时纵轴 / 朔望扣置）、
**无尽 · 衍时纪**（单人闯关 · 商店构筑 · 节令牌 / 符箓 / 遗物 / 优惠券），另有菜单底部的
**每日挑战**（固定天时天罚 + 连胜）、**成就**（23 条 + 局外成长）、**战报**（逐手复盘 / 导出 JSON · Markdown）。

## 目录

```
Evolsola/
  project.godot / export_presets.cfg
  scenes/        Main.tscn（主场景）+ Selftest / Parity / UITest / Shot（测试场景，不进发布包）
  scripts/
    core/        rng.gd（mulberry32，与 JS 同构）· data.gd（Autoload Data）· rules.gd（纯函数规则层）
                 game.gd（Autoload Game，多人对局状态机，同步 step()）
                 rogue_defs.gd（衍时纪静态数值表：节令牌 / 符箓 / 优惠券 / 劫 / 遗物 / 目标分曲线）
                 rogue.gd（Autoload Rogue，单人闯关状态机）· ach.gd（Autoload Ach，成就）
                 daily.gd（Autoload Daily，每日挑战条件与连胜）· replay.gd（Autoload Replay，战报）
    ui/          app.gd（菜单 / 牌桌 / 衍时纪 / 商店 / 弹窗 / 响应式 / 安全区）· card_view.gd（纯绘制牌面）
                 hero_banner.gd（菜单主视觉）· drag_scroll.gd（触屏拖动滚动）
    tests/       selftest.gd · parity.gd · uitest.gd · shot.gd
  data/          game_data.json（从 ../assets/data.js + engine.js 导出）
                 parity_trace.json（JS 轨迹，仅测试用）
  tools/         export_data.js · parity_trace.js · web_check.mjs · web_app_check.mjs（模拟 B 站 App 容器）
                 web_adapter.js（注入 Web 包的容器适配层）· pack_web.py（注入 + 打 zip）· make_poster.py（封面合成）
  assets/        cards/ comic/ audio/ frames/（即梦卡框 + 卡背）fonts/（Noto Sans SC / 思源宋体牌面子集 + OFL）
                 icon_small.png menu-hero.jpg
  poster_1200x900.jpg（上传用封面）
  build/         web/（导出的 Web 包）· evolsola-web.zip（上传用）
```

## 美术（全部图片已重绘为「哥特手绘 · 中式萌」）

- 生成：即梦 `seedream_5.0_lite`（free 档）文生图，原始 2K/3K 图在仓库根 `art/gothic/raw/`
  （36 张卡图 `card_c01..c36.png`、4 页漫画 `comic_p1..p4.png`、`hero.png`、`icon.png`、`poster.png`）。
- 后处理：`python art/gothic/apply.py all` —— 卡图裁 320×320 JPG、漫画 1280×720、主视觉 1600×640、
  图标居中裁方加圆角透明写 `assets/icon_small.png`；然后 `godot --headless --path Evolsola --import`。
- 海报：`python Evolsola/tools/make_poster.py` 以 `art/gothic/raw/poster.png` 为底，叠夜空渐变 / 星点 /
  金色标题与底栏文字 / 金线边框，输出 `poster_1200x900.jpg`（根目录 `toy-poster-1200x900.png` 为同一张图）。
- 字体：`assets/fonts/NotoSansSC-Subset.woff2` 用 `python art/gothic/_subset.py` 从系统
  `NotoSansSC-VF.ttf`（wght 400）按 `Evolsola/scripts/**/*.gd` + `data/*.json` 里出现的全部字符重新子集化
  （新增文案出现缺字时重跑即可）；牌面牌名 / 数字 / 日期用 `assets/fonts/NotoSerifSC-Card.woff2`
  （`python art/gothic/_subset_serif.py`，从 `NotoSerifSC-VF.ttf` wght 650 只取牌名与日期用字，约 18 KB）。
- 卡牌：`assets/frames/frame_{spring,summer,autumn,winter,festival}.png`（240×360 RGBA，哥特尖拱窗卡框，
  青色玻璃区抠成透明孔）+ `card_back.png`（卡背），由 `python art/gothic/make_card_frames.py` 从
  `art/gothic/raw/frame_*_v2.png` / `card_back.png` 处理：识别玻璃 mask 抠洞（含去青边）、把 AI 画的空心圆章
  扩散抹平、切圆角；每张框的牌名落点 / 铭牌位置写入 `art/gothic/frames_layout.json`，并同步进
  `scripts/ui/card_view.gd` 的 `FRAMES` 表。牌面结构：圆角底托 + 投影 → 插画 cover 裁切铺进拱窗 → 卡框贴图
  → 宋体牌名（落绶带）/ 左上季序角标 / 右上明暗角标 / 底部铭牌（非经典显示 `数字·数字`，经典显示中文日期）。
  牌面比例 2:3：桌面 92×138（小 68×102），手机紧凑 78×117（小 56×84）。

- 界面排版：正文与按钮文字统一居中（`_lab()` 默认 `HORIZONTAL_ALIGNMENT_CENTER`，`_btn()` 居中；
  HFlow 容器一律 `ALIGNMENT_CENTER`）。低频入口折叠进「更多 ⋯」：菜单顶栏（故事 / 成就 / 战报 / 音乐）、
  牌桌顶栏（记录 / 规则 / 音乐）、衍时纪顶栏（战报 / 规则 / 音乐，手牌只留底部操作栏入口）、
  弹窗底栏（摊牌的回看/牌库、终局与结算的复制/复盘、漫画的跳过）——`_modal` 的按钮字典标 `"hidden": true`
  即折进底栏「更多 ⋯」，UITest 用 `_reveal_btn()` 先展开再点。文案做了精简（顶栏不重复 HUD 的规则与执庄、
  商店摘要压缩到一行、成就统计拆两行、战报说明去掉重复句）。

## 单一真源与规则等价

- 数据与规则数值来自 HTML 原版：`node tools/export_data.js` 重新导出 `data/game_data.json`。
- 规则等价用「同种子 + 同动作策略」双跑护栏：`node tools/parity_trace.js` 用 JS 原版跑 18 局
  （模式 1/2 × 2/3/4 人 × 3 个种子）导出每回合发牌、摊牌、记录、终局快照；
  Godot 侧 `Parity.tscn` 重放并逐字段比对，18/18 `MATCH`。
- 移植过程中发现并修复了 HTML 原版的一个 bug：`assets/engine.js` 里 `sameSeason` 用
  `Object.values(countMap(...))` 取 Map 的值恒为空数组，导致节日牌「社日」的「两张同季 → 倍率 +4」永远不触发。
  已改为 `countMap(...).values()`，两侧同时生效（`data/game_data.json` 与 `parity_trace.json` 已随之重导）。

## 验证矩阵（全部 headless 可跑）

```bash
python <skill>/scripts/godot_lint.py Evolsola                 # 0 errors / 0 warnings
godot --headless --path Evolsola res://scenes/Selftest.tscn   # SELFTEST OK: checks=194
godot --headless --path Evolsola res://scenes/Parity.tscn     # PARITY OK: cases=18
godot --headless --path Evolsola res://scenes/UITest.tscn     # UI SMOKE TEST PASS: checks=1364
node Evolsola/tools/web_check.mjs                             # 真实 Chrome 无头：启动 + 安全区对照（4 checks）
node Evolsola/tools/web_app_check.mjs                         # 模拟 B 站 App 容器（980 宽 iframe / 底部被占 / 非沉浸 safeArea.top=0）：16 checks
```

- `Selftest`：数据 / 随机源 / 牌型与稀有档 / 十六点 / combo / 计分 / 整局筹码守恒与同种子复现。
- `Parity`：见上。
- `UITest`：真实 `push_input` 点击走完 菜单 → 规则/故事弹窗 → 选模式与人数 → 进入 → 手段/算分明细/
  牌库/记录弹窗 → 跟注打完一局 → 摊牌 → 终局 → 再来一局 → 退出；以及 **衍时纪** 全流程：选无尽 →
  开场弹窗 → 选牌/预览/打出 → 弃牌 → 手牌/规则/战报弹窗 → 过关结算 → 商店买节令牌 → 下一关 →
  跳过换符箓 → 劫 → 失败结算 → 战报复盘 → 导出 → 退出 → 每日挑战入口；并在 **桌面 1280×800、手机竖屏
  400×800、手机横屏 760×360、平板竖屏 768×1024** × 顶部安全区 48 下断言：内容区顶边、每个按钮的顶部与
  四边都在安全区 / 视口内；横屏牌桌与衍时纪牌桌拖动滚动生效且行动栏可见。
- `Shot`（非 headless，开发用）：`EVOLSOLA_SHOT_MODE=menu|table|showdown|end|rules|deck` 及
  `rogue_select|rogue_play|rogue_shop|rogue_jokers|rogue_rules|rogue_end|rogue_reports|rogue_replay|rogue_daily|rogue_hand|...`、
  `EVOLSOLA_SHOT_SIZE=400x800`、`EVOLSOLA_SHOT_INSET=48`、`EVOLSOLA_SHOT_BAND=1`（把安全区画成红带）。

## 响应式与安全区

- 基准分辨率：桌面 `1280×800`（非紧凑）、手机竖屏 `400×800`、手机横屏 `760×360`、平板竖屏 `760×1080`；
  `canvas_items + expand`，逻辑尺寸随窗口宽高比扩展，紧凑模式字号系数 `_fscale` 随 CSS 缩放补偿。
- 顶部安全区 `TOP_SAFE_CSS = 52`（CSS 像素，宿主悬浮条 44px + 8px 余量），换算成逻辑像素
  `52 × 逻辑宽 / CSS 宽` 后加到 `_margin.margin_top`，弹窗居中容器 `offset_top` 同步让出。
- 检测优先级：环境变量 `EVOLSOLA_TOP_INSET`（逻辑像素，测试用）> URL `?top_inset=N`（`0` 强制关闭）>
  B 站 App 容器安全区（`window.__EVOL_SAFE_TOP/BOTTOM`，见下）> JS 检测（iframe / `window.self!==window.top` /
  host 或 path 含 `bilibili`、`/toy/`、`taptap`、`tap.io`）> 0（独立打开不预留）。
- **B 站 App 竖屏出界修复**：`tools/web_adapter.js` 由 `tools/pack_web.py` 注入 `build/web/index.html`。
  在 App 内动态加载官方 `toy-sdk.js`，用 `toy.getContainerState()` / `toy.onContainerChange()` 的
  `viewport`（CSS px）与 `safeArea` 约束页面：覆盖 `window.innerWidth/innerHeight`、给 `html/body` 定宽高，
  Godot 轮询到尺寸变化后自动重设 canvas；`safeArea` 写入 `window.__EVOL_SAFE_TOP/BOTTOM`，`app.gd` 换算成
  逻辑像素加到 `_margin` 顶 / 底（`_compute_top_inset` / `_compute_bottom_inset`），`_window_css_size()`
  优先读 `window.__EVOL_CSS()`。App 外（无 `toy` 或调用抛 `unsupported`）保持原生行为不变。
  注意两点（真机踩坑）：① `JavaScriptBridge.eval` 把 JS 布尔 `true/false` 传成整数 `1/0`，不能写 `== true`；
  ② App 非沉浸竖屏 SDK 常返回 `safeArea.top=0`，但状态栏与顶部悬浮胶囊（实测胶囊底约 81 CSS px）仍盖在 WebView 上，
  因此 `in_app` 非沉浸竖屏取 `max(safeArea.top, 86 CSS px)`、横屏取 `max(sa, 36 CSS px)`、沉浸态取 `max(sa, 20)`，
  并由 0.5s Timer 轮询兜底 SDK 异步到达但不触发窗口 resize 的情况；调试值写在 `window.__EVOL_INSETS`。
  牌桌竖屏紧凑宽度（`_logical.x=400`，内容宽 380）：3 个对手面板各 118 宽（牌 50×75）一屏放下（≥4 个对手才横滑）；
  进阶「过去/现在/未来」满 4 张小牌时手牌用 76×114、时间轴小牌用 45×68（`_me_panel` 最小宽 356 < 364 内宽），
  防止子控件最小宽度把根 `col` 撑宽导致整行右溢出屏幕。
- 手机横屏高度只有 ~300：牌桌把「HUD + 自己的手牌/时间轴 + 对手 + 算分明细」放进纵向拖动滚动区，
  顶栏与行动栏固定；菜单把主视觉与模式卡放进滚动区，「人数 + 进入」固定在视口底部。

## 导出与上传

```bash
godot --headless --path Evolsola --import
mkdir -p Evolsola/build/web
godot --headless --path Evolsola --export-release "Web" build/web/index.html
python Evolsola/tools/pack_web.py     # 注入 web_adapter.js + 打 evolsola-web.zip（排除 *.import）

# 首次创建（slug 发布后不可改）；日常更新走 toy update <id> build/evolsola-web.zip
toy create Evolsola/build/evolsola-web.zip --title "衍时纪 · 朔望新章" --slug yanshiji-shuowang \
  --category GAME --visibility public --theme dark \
  --icon Evolsola/assets/icon_small.png --poster Evolsola/poster_1200x900.jpg --watermark
```

- 单线程 Web 导出（`variant/thread_support=false`），宿主没有 COOP/COEP 也能启动。
- 卡图 / 漫画 / 封面用有损 WebP 导入（`compress/mode=1, lossy_quality=0.85`）；卡框 PNG 开 mipmap
  （`mipmaps/generate=true`）。`index.pck` 约 7.6 MB，zip 约 17.0 MB（其中 wasm 压缩后 9.1 MB）。
- `exclude_filter` 排除全部测试脚本/场景、`tools/*`、`*.md`、`data/parity_trace.json`、`build/*`；
  pck 已核验不含 selftest / parity_trace / 测试场景。

## 范围

- 已移植：经典 / 进阶两个多人模式（含下注、加注、梭哈、赌命、出千、喝破、改判朔望、节日牌效果、
  算分明细、牌库、牌局记录、规则、故事漫画、两首循环音乐开关、挑战链接复制）。
- 已移植：**无尽 · 衍时纪**（8 大轮 × 3 关 小关/大关/劫，基础 24 关后收手或无尽加码；4 次出牌、3 次弃牌、
  8 张手牌；商店四类货架：节令牌 / 符箓 / 牌型强化 / 优惠券，可刷新可卖出；跳过换符箓；劫后三选一遗物）；
  **每日挑战**（固定天时天罚、连胜入 Daily）；**成就** 23 条（Ach.fire 接入多人对局、衍时纪与每日，
  解锁 toast、成长分、终局「本局解锁成就」）；**战报**（逐手快照、步进复盘、导出 JSON / Markdown 并复制剪贴板、
  复制战绩与挑战链接）。
- 差异：HTML 原版的 canvas 结果分享图（`assets/share.js`）未移植，改为复制战绩文本 / 挑战链接 / 战报导出。
