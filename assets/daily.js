/* 《衍时纪 · 朔望月》—— 每日挑战
 *
 * 每天给所有玩家同一套固定起始条件（日期哈希 + 固定修饰词），起点公平；
 * 每人每天只有一次有效尝试，成绩进排行榜，连续完成天数计入连胜。
 *
 * 修饰词效果定义在 assets/rogue.js（DAILY_POS / DAILY_NEG），这里只负责：
 *   · 按「日期 + 版本 + 盐」哈希，稳定挑出一正一负两条修饰词
 *   · 记录「今天是否已打」与「连胜天数」（localStorage 兜底，Toy 环境同步到云，换设备不丢）
 *
 * 牌序的同题由 E1 种子化保证：闯关开局用 Daily.hash(date + ':deck') 作种子
 * （见 assets/rng.js 的 Rng.resolve），所以同一天所有玩家的洗牌 / 商店 / 劫的顺序也完全一致。
 */
(function () {
  'use strict';

  const KEY = 'ysj_daily_v1';
  const VERSION = '2.5';
  const SALT = 'evolsol-daily';
  const TB = window.ToyBridge;

  const hasLS = function () { try { return typeof localStorage !== 'undefined' && !!localStorage; } catch (e) { return false; } };
  const pad2 = n => ('0' + n).slice(-2);

  function dateStr(d) {
    d = d || new Date();
    return d.getFullYear() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate());
  }

  // FNV-1a：把字符串稳定散列成 32 位无符号整数
  function hash(s) {
    let h = 2166136261;
    for (let i = 0; i < s.length; i++) {
      h ^= s.charCodeAt(i);
      h = Math.imul(h, 16777619);
    }
    return h >>> 0;
  }

  function pick(arr, salt) {
    if (!arr || !arr.length) return null;
    return arr[hash(salt) % arr.length];
  }

  function posPool() { return (window.Rogue && window.Rogue.DAILY_POS) || []; }
  function negPool() { return (window.Rogue && window.Rogue.DAILY_NEG) || []; }

  /** 今天的固定条件：一正一负，同一天全世界玩家一致 */
  function today() {
    const d = dateStr();
    const pos = pick(posPool(), d + ':pos:' + SALT + ':' + VERSION);
    const neg = pick(negPool(), d + ':neg:' + SALT + ':' + VERSION);
    return {
      date: d,
      pos: pos ? pos.id : null,
      neg: neg ? neg.id : null,
      posText: pos ? pos.text : '',
      negText: neg ? neg.text : ''
    };
  }

  function read() {
    if (!hasLS()) return {};
    try { const t = localStorage.getItem(KEY); return t ? JSON.parse(t) : {}; } catch (e) { return {}; }
  }
  function write(o) {
    if (!hasLS()) return;
    try { localStorage.setItem(KEY, JSON.stringify(o)); } catch (e) { }
  }

  /* ---------------- 云同步（E3）：照抄 ach.js 的「内存优先 + queue/flush + localStorage 兜底」 ---------------- */
  function sync(s) {
    // 非 Toy 环境不往云队列里塞东西（localStorage 已兜底），避免污染未落盘的队列
    if (!TB || !TB.CAP.cloud) return;
    try { TB.queue(KEY, JSON.stringify(s)); TB.flush(); } catch (e) { }
  }

  function mergeDaily(local, remote) {
    local = local || {}; remote = remote || {};
    const out = { byDate: {}, last: '', lastDone: '', streak: 0, bestStreak: 0 };
    const bd = out.byDate;
    if (local.byDate) for (const k in local.byDate) bd[k] = local.byDate[k];
    if (remote.byDate) for (const k in remote.byDate) if (!bd[k]) bd[k] = remote.byDate[k];
    out.bestStreak = Math.max(local.bestStreak || 0, remote.bestStreak || 0);
    // 连胜连续性以「最近一次完成日期」更新的那份为准
    if ((remote.lastDone || '') > (local.lastDone || '')) {
      out.lastDone = remote.lastDone || ''; out.streak = remote.streak || 0; out.last = remote.last || '';
    } else {
      out.lastDone = local.lastDone || ''; out.streak = local.streak || 0; out.last = local.last || '';
    }
    return out;
  }

  /** 启动时把云端存档拉回本地（换设备连胜不丢） */
  async function init() {
    if (!TB || !TB.CAP.cloud) return;
    try {
      const kv = await TB.load([KEY]);
      if (kv && kv[KEY]) {
        const remote = JSON.parse(kv[KEY]);
        write(mergeDaily(read(), remote));
      }
    } catch (e) { }
  }

  function played(date) {
    const s = read();
    return (s.byDate && s.byDate[date]) || null;
  }

  /** 打完一局（无论输赢 / 收手 / 失败）都会记录；只有第一次有效 */
  function record(result) {
    if (!result) return null;
    const date = result.date || dateStr();
    const s = read();
    if (!s.byDate) s.byDate = {};
    if (!s.byDate[date]) {
      s.byDate[date] = {
        tier: result.tier, blind: result.blind, win: !!result.win,
        blindsCleared: result.blindsCleared, totalScore: result.totalScore, coins: result.coins
      };
      const yesterday = dateStr(new Date(Date.now() - 86400000));
      const prevBest = s.bestStreak || 0;
      s.last = date;
      s.streak = (s.lastDone && s.lastDone === yesterday) ? ((s.streak || 0) + 1) : 1;
      s.lastDone = date;
      if (!s.bestStreak || s.streak > s.bestStreak) s.bestStreak = s.streak;
      write(s);
      // E3：每日战绩落云（换设备连胜不丢）
      sync(s);
      // E2：连胜峰值刷新时，同步刷一下「局外成长」榜（board 5）
      if (s.bestStreak !== prevBest && window.Ach && window.Ach.submitGrowth) {
        try { window.Ach.submitGrowth(); } catch (e) { }
      }
    }
    return played(date);
  }

  /** 当前连胜：只有「今天」或「昨天」还连着才显示，断档即归零（历史峰值另存） */
  function streak() {
    const s = read();
    if (s.lastDone && (s.lastDone === dateStr() || s.lastDone === dateStr(new Date(Date.now() - 86400000)))) {
      return s.streak || 0;
    }
    return 0;
  }

  function bestStreak() { return read().bestStreak || 0; }

  function _reset() { if (hasLS()) { try { localStorage.removeItem(KEY); } catch (e) { } } }

  window.Daily = {
    today: today, played: played, record: record, streak: streak,
    bestStreak: bestStreak, hash: hash, init: init, _reset: _reset
  };
})();
