/* 《衍时纪 · 朔望月》—— 每日挑战
 *
 * 每天给所有玩家同一套固定起始条件（日期哈希 + 固定修饰词），起点公平；
 * 每人每天只有一次有效尝试，成绩进排行榜，连续完成天数计入连胜。
 *
 * 修饰词效果定义在 assets/rogue.js（DAILY_POS / DAILY_NEG），这里只负责：
 *   · 按「日期 + 版本 + 盐」哈希，稳定挑出一正一负两条修饰词
 *   · 记录「今天是否已打」与「连胜天数」（localStorage，非 Toy 环境也生效）
 *
 * 不做种子重放：项目洗牌 / 商店 / AI 用 Math.random（见仓库技术约定），
 * 每日只固定「初始条件」，不固定每张牌的顺序。
 */
(function () {
  'use strict';

  const KEY = 'ysj_daily_v1';
  const VERSION = '2.5';
  const SALT = 'evolsol-daily';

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
      s.last = date;
      s.streak = (s.lastDone && s.lastDone === yesterday) ? ((s.streak || 0) + 1) : 1;
      s.lastDone = date;
      if (!s.bestStreak || s.streak > s.bestStreak) s.bestStreak = s.streak;
      write(s);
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
    bestStreak: bestStreak, hash: hash, _reset: _reset
  };
})();
