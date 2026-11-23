/* 《衍时纪 · 朔望月》—— 结果分享图（E4）
 *
 * web 端的 share / saveImageToAlbum 都是 unsupported，所以分享图必须自己用 canvas 画。
 * 600×800 逻辑画布，导出 2 倍图 1200×1600；下载 + 复制两条路都留（iframe 里下载可能被拦）。
 *
 * 布局：
 *   顶部   标题「衍时纪 · 朔望」+ 日期 + 模式名
 *   中部   这局的核心数字（无尽 = 走到第几大轮；其余 = 单局成绩）
 *   中下   关键一手：牌面 + 成立的牌型名（本作最独特的东西）
 *   底部   二维码（toy.getQrCode，失败则省去）+ 固定链接
 *
 * 挂到 window.Share。所有 DOM / SDK 操作都判空，非 Toy 环境静默降级。
 */
(function () {
  'use strict';

  const W = 600, H = 800;
  const BRAND = '衍时纪 · 朔望';
  const URL_TEXT = 'bilibili.com/toy/Evolsol';

  const COL = {
    paper: '#fffdf7',
    ink: '#2f2a21',
    ink2: '#584f3f',
    dim: '#8b8272',
    gold: '#a8842c',
    gold2: '#8a6a1c',
    goldSoft: '#f3e9cf',
    moon: '#e9cd82',
    night: '#141b2e',
    night2: '#0d1220',
    spring: '#3f8050', summer: '#bc5236', autumn: '#ad7d1e', winter: '#3f6389'
  };

  const pad2 = n => ('0' + n).slice(-2);
  function dateStr(d) {
    d = d || new Date();
    return d.getFullYear() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate());
  }
  function seasonCls(s) { return { '春': 'spring', '夏': 'summer', '秋': 'autumn', '冬': 'winter' }[s] || 'spring'; }
  function seasonColor(s) { return COL[seasonCls(s)]; }

  function roundRect(ctx, x, y, w, h, r) {
    r = Math.min(r, w / 2, h / 2);
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.arcTo(x + w, y, x + w, y + h, r);
    ctx.arcTo(x + w, y + h, x, y + h, r);
    ctx.arcTo(x, y + h, x, y, r);
    ctx.arcTo(x, y, x + w, y, r);
    ctx.closePath();
  }

  function text(ctx, s, x, y, opt) {
    opt = opt || {};
    ctx.save();
    ctx.fillStyle = opt.color || COL.ink;
    ctx.font = (opt.weight ? opt.weight + ' ' : '') + (opt.size || 16) + 'px ' + (opt.font || '"PingFang SC","Microsoft YaHei",sans-serif');
    ctx.textAlign = opt.align || 'left';
    ctx.textBaseline = opt.baseline || 'alphabetic';
    ctx.fillText(s, x, y);
    ctx.restore();
  }

  // 背景：夜色渐变 + 一轮金月 + 星点
  function drawBase(ctx) {
    const g = ctx.createLinearGradient(0, 0, 0, H);
    g.addColorStop(0, COL.night);
    g.addColorStop(0.55, COL.night2);
    g.addColorStop(1, '#18223a');
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, W, H);

    // 星点（固定位置，不依赖随机，保证分享图稳定）
    const stars = [[40, 60], [90, 150], [520, 80], [560, 180], [80, 620], [540, 640], [300, 40], [470, 260]];
    ctx.fillStyle = 'rgba(233,205,130,.5)';
    for (const s of stars) { ctx.beginPath(); ctx.arc(s[0], s[1], 1.6, 0, Math.PI * 2); ctx.fill(); }

    // 月
    const mx = W / 2, my = 150;
    const halo = ctx.createRadialGradient(mx, my, 20, mx, my, 160);
    halo.addColorStop(0, 'rgba(233,205,130,.32)');
    halo.addColorStop(1, 'rgba(233,205,130,0)');
    ctx.fillStyle = halo;
    ctx.beginPath(); ctx.arc(mx, my, 160, 0, Math.PI * 2); ctx.fill();

    ctx.fillStyle = COL.moon;
    ctx.beginPath(); ctx.arc(mx, my, 54, 0, Math.PI * 2); ctx.fill();
    ctx.fillStyle = 'rgba(20,27,46,.85)';
    ctx.beginPath(); ctx.arc(mx - 18, my - 10, 46, 0, Math.PI * 2); ctx.fill();
  }

  function drawCard(ctx, x, y, w, h, card) {
    const sc = seasonColor(card && card.season);
    roundRect(ctx, x, y, w, h, 8);
    ctx.fillStyle = COL.paper;
    ctx.fill();
    ctx.lineWidth = 2;
    ctx.strokeStyle = sc;
    ctx.stroke();

    // 顶部季色条
    ctx.fillStyle = sc;
    roundRect(ctx, x + 6, y + 6, w - 12, 4, 2); ctx.fill();

    const name = (card && card.name) || '—';
    text(ctx, name, x + w / 2, y + h * 0.58, { size: Math.min(20, Math.floor(w * 0.24)), weight: '600', align: 'center', color: COL.ink });
    const sub = card && card.sub ? card.sub : (card && card.type ? card.type : '');
    if (sub) text(ctx, sub, x + w / 2, y + h * 0.84, { size: 10, align: 'center', color: COL.dim });
  }

  function render(opts) {
    opts = opts || {};
    const canvas = document.createElement('canvas');
    canvas.width = W * 2; canvas.height = H * 2;
    const ctx = canvas.getContext('2d');
    ctx.scale(2, 2);
    drawBase(ctx);

    // —— 顶部：标题 + 日期 + 模式名 ——
    text(ctx, BRAND, W / 2, 260, { size: 30, weight: '700', align: 'center', color: COL.moon, font: '"STKaiti","KaiTi","Songti SC",serif' });
    text(ctx, dateStr() + '　·　' + (opts.mode || ''), W / 2, 292, { size: 15, align: 'center', color: 'rgba(233,205,130,.9)' });

    // —— 中部：核心数字 ——
    text(ctx, opts.bigLabel || '本局成绩', W / 2, 350, { size: 15, align: 'center', color: 'rgba(233,205,130,.75)' });
    text(ctx, opts.bigValue || '—', W / 2, 430, { size: Math.min(92, (opts.bigValue && opts.bigValue.length > 6 ? 64 : 92)), weight: '700', align: 'center', color: COL.paper });
    if (opts.bigSub) text(ctx, opts.bigSub, W / 2, 468, { size: 18, align: 'center', color: COL.moon });

    // 每日挑战额外一行：今日名次 + 连胜
    if (opts.daily && (opts.daily.rank || opts.daily.streak)) {
      const bits = [];
      if (opts.daily.rank) bits.push('今日第 ' + opts.daily.rank + ' 名');
      if (opts.daily.streak) bits.push('连胜 ' + opts.daily.streak + ' 天');
      text(ctx, bits.join('　·　'), W / 2, 496, { size: 16, align: 'center', color: COL.goldSoft });
    }

    // —— 中下：关键一手（牌面 + 成立的牌型名，本作最独特的东西） ——
    const cards = opts.cards || [];
    if (cards.length || opts.handText) {
      const cy = 540;
      text(ctx, '关键一手', W / 2, cy - 6, { size: 15, align: 'center', color: 'rgba(233,205,130,.8)' });
      if (cards.length) {
        const cw = 84, ch = 112, gap = 14;
        const total = cards.length * cw + (cards.length - 1) * gap;
        let cx = (W - total) / 2;
        for (const c of cards) { drawCard(ctx, cx, cy + 14, cw, ch, c); cx += cw + gap; }
      }
      if (opts.handText) {
        text(ctx, '成立：' + opts.handText, W / 2, cy + 14 + 112 + 40, { size: 18, weight: '600', align: 'center', color: COL.paper });
      }
    }

    // —— 底部：二维码 + 链接 ——
    ctx.fillStyle = 'rgba(255,255,255,.04)';
    ctx.fillRect(0, H - 60, W, 60);
    text(ctx, URL_TEXT, W / 2, H - 30, { size: 15, align: 'center', color: 'rgba(233,205,130,.85)' });

    return canvas;
  }

  // 尝试拿二维码图片；拿不到就返回 null（底部只留文字链接）
  async function getQr() {
    const t = (typeof window !== 'undefined' && window.toy) || null;
    if (!t || typeof t.getQrCode !== 'function') return null;
    try {
      const r = await t.getQrCode();
      let src = null;
      if (typeof r === 'string') src = r;
      else if (r && typeof r === 'object') src = r.url || r.src || r.data || r.qrCode || r.qrcode || r.image;
      if (!src) return null;
      if (typeof src !== 'string') return null;
      if (!/^(data:image|https?:|\/)/i.test(src)) return null;
      const img = new Image();
      img.crossOrigin = 'anonymous';
      await new Promise(function (res) { img.onload = res; img.onerror = res; img.src = src; });
      return (img.naturalWidth > 0) ? img : null;
    } catch (e) { return null; }
  }

  function flash(btn, txt) {
    if (!btn) return;
    const old = btn.textContent;
    btn.textContent = txt;
    setTimeout(function () { try { btn.textContent = old; } catch (e) { } }, 1800);
  }

  function exportPng(canvas, btn) {
    const fn = '衍时纪-' + dateStr() + '.png';
    if (canvas.toBlob) {
      canvas.toBlob(function (blob) {
        if (!blob) { flash(btn, '生成失败'); return; }
        // ① 下载（iframe 里可能被拦，失败不抛）
        try {
          const a = document.createElement('a');
          a.href = URL.createObjectURL(blob);
          a.download = fn;
          document.body.appendChild(a);
          a.click();
          document.body.removeChild(a);
        } catch (e) { }
        // ② 复制图片（手机端更常用）
        try {
          if (navigator.clipboard && navigator.clipboard.write) {
            navigator.clipboard.write([new ClipboardItem({ 'image/png': blob })])
              .then(function () { flash(btn, '已复制图片 ✓'); })
              .catch(function () { flash(btn, '复制不支持，请用下载'); });
            return;
          }
        } catch (e) { }
        flash(btn, '已生成图片 ✓');
      }, 'image/png');
    } else {
      flash(btn, '当前环境不支持');
    }
  }

  /** 主入口：render + 拿二维码 + 导出。opts 见 render 的字段约定。 */
  async function share(opts, btn) {
    let canvas;
    try { canvas = render(opts); } catch (e) { flash(btn, '生成失败'); return; }
    const qr = await getQr();
    if (qr) {
      try {
        // ctx 仍带着 render() 里设的 2x scale，直接按逻辑坐标画在底部左下
        const ctx = canvas.getContext('2d');
        const qs = 48, qx = 46, qy = H - 54;
        ctx.fillStyle = COL.paper;
        ctx.fillRect(qx - 3, qy - 3, qs + 6, qs + 6);
        ctx.drawImage(qr, qx, qy, qs, qs);
      } catch (e) { }
    }
    exportPng(canvas, btn);
  }

  window.Share = {
    render: render,
    exportPng: exportPng,
    share: share,
    _dateStr: dateStr
  };
})();
