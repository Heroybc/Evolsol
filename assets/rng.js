/* assets/rng.js —— 全局可复现随机源（mulberry32）
 *
 * 为什么要有它：
 *   · 每日挑战要「全天全站同一副牌」，战报要能「重放这局」，
 *     ?seed= 挑战链接要能「同一副牌比一比」——这三件事的前提都是同一个：随机数可复现。
 *   · 之前洗牌 / 商店 / AI 都用 Math.random，无法回放。现在统一走 window.Rng。
 *
 * 用法：
 *   Rng.seed(n)      // 设种子（uint32）
 *   Rng.next()       // [0,1) 浮点
 *   Rng.int(n)       // [0,n) 整数
 *   Rng.state        // 当前内部状态（战报里存这个，回放时 seed 回去）
 *   Rng.resolve(d)   // 三源取种子：① ?seed= ② 每日哈希 ③ 随机
 *   Rng.shareUrl()   // 挑战分享链接（固定写 B 站地址，见任务书 0.2.3）
 *
 * 不改 fx.js / toy.js 里的 Math.random（视觉噪点、退避抖动，与逻辑无关）。
 */
(function () {
  'use strict';

  let s = 0;
  function seed(n) { s = (n >>> 0) || 0x9e3779b9; }
  function next() {
    s = (s + 0x6D2B79F5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }
  function int(n) { return Math.floor(next() * n); }

  // 种子三源，优先级从高到低：
  //   ① ?seed= 挑战链接（读 URL 参数）
  //   ② 每日挑战：Daily.hash(date + ':deck') —— 全天全站同一个
  //   ③ 普通局：随机，但要把结果记进对局状态（战报用它回放）
  function resolve(isDaily) {
    let q = null;
    try { q = new URLSearchParams(window.location.search); } catch (e) { }
    if (q) {
      const v = parseInt(q.get('seed'), 10);
      if (!isNaN(v)) return v >>> 0;
    }
    if (isDaily && window.Daily) return window.Daily.hash(window.Daily.today().date + ':deck') >>> 0;
    return (Date.now() ^ (Math.floor(Math.random() * 0xffffffff))) >>> 0;
  }

  // 分享链接固定写 B 站地址：iframe 里 location.origin 是 bilibilitoy.com，
  // 那个地址打开是裸应用、没登录没侧栏（任务书 0.2.3）。
  function shareUrl(seed, modeId) {
    const base = 'https://www.bilibili.com/toy/Evolsol/index.html';
    const q = [];
    if (seed != null && seed !== '') q.push('seed=' + (seed >>> 0));
    if (modeId != null && modeId !== '') q.push('mode=' + modeId);
    return base + (q.length ? '?' + q.join('&') : '');
  }

  function fallbackCopy(text) {
    try {
      const ta = document.createElement('textarea');
      ta.value = text;
      ta.style.position = 'fixed'; ta.style.opacity = '0';
      document.body.appendChild(ta);
      ta.focus(); ta.select();
      const ok = document.execCommand('copy');
      document.body.removeChild(ta);
      return ok;
    } catch (e) { return false; }
  }

  // 复制文本：优先 clipboard API，回退 execCommand（Toy iframe 里可能被拦）
  function copy(text, onOk, onFail) {
    const done = function (ok) { if (ok) { if (onOk) onOk(); } else if (onFail) onFail(); return ok; };
    if (navigator && navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(function () { done(true); }, function () { done(fallbackCopy(text)); });
      return;
    }
    done(fallbackCopy(text));
  }

  window.Rng = {
    seed: seed, next: next, int: int, resolve: resolve,
    shareUrl: shareUrl, copy: copy,
    get state() { return s; },
    set state(v) { s = v | 0; }
  };
})();
