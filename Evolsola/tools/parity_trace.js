/* parity_trace.js — 用「同一种子 + 同一套固定动作脚本」驱动 HTML 原版多人局，
 * 输出状态轨迹 JSON，供 Godot 侧 scripts/tests/parity.gd 逐字段比对（规则等价证据）。
 * 用法: node tools/parity_trace.js [输出路径]
 */
'use strict';
const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..', '..');
const OUT = process.argv[2] || path.join(__dirname, '..', 'data', 'parity_trace.json');

function makeEl(tag) {
  const el = {
    tagName: tag, style: {}, children: [], _html: '', textContent: '',
    disabled: false, scrollTop: 0, scrollHeight: 0, onclick: null,
    value: '3', className: '', id: '', title: '', _parent: null, _attrs: {},
    set innerHTML(v) { this._html = v; this.children = []; },
    get innerHTML() { return this._html; },
    appendChild(c) { if (c && typeof c === 'object') c._parent = el; this.children.push(c); return c; },
    insertAdjacentHTML(p, h) { this._html += h; },
    addEventListener() {},
    setAttribute(k, v) { el._attrs[k] = String(v); },
    getAttribute(k) { return k in el._attrs ? el._attrs[k] : null; },
    querySelector() { return null; },
    closest() { return null; },
    getBoundingClientRect() { return { width: 0, height: 0 }; },
    classList: {
      add(c) { const a = el.className.split(/\s+/).filter(Boolean); if (a.indexOf(c) < 0) a.push(c); el.className = a.join(' '); },
      remove(c) { el.className = el.className.split(/\s+/).filter(x => x && x !== c).join(' '); },
      toggle(c, on) { if (on === undefined) on = !el.classList.contains(c); if (on) el.classList.add(c); else el.classList.remove(c); },
      contains(c) { return el.className.split(/\s+/).indexOf(c) >= 0; }
    }
  };
  return el;
}

const els = {};
const documentStub = {
  body: makeEl('body'),
  _ls: {},
  getElementById(id) { return els[id] || (els[id] = makeEl('div')); },
  createElement(tag) { return makeEl(tag); },
  addEventListener(type, fn) { (this._ls[type] = this._ls[type] || []).push(fn); },
  removeEventListener() {}
};
const timers = [];
global.window = global;
global.document = documentStub;
global.setTimeout = function (fn) { timers.push(fn); return timers.length; };
global.addEventListener = function () {};
try { Object.defineProperty(global, 'navigator', { value: { userAgent: 'node' }, configurable: true }); } catch (e) {}
global.localStorage = {
  _m: {},
  getItem(k) { return k in this._m ? this._m[k] : null; },
  setItem(k, v) { this._m[k] = String(v); },
  removeItem(k) { delete this._m[k]; }
};

function load(f) {
  const code = fs.readFileSync(path.join(ROOT, f), 'utf8');
  (0, eval)(code);
}
load('assets/rng.js');
load('assets/data.js');
load('assets/engine.js');
load('assets/game.js');

const G = window.__game;
localStorage.setItem('sw_comic_seen', '1');
localStorage.setItem('sw_tut_v1_1', '1');
localStorage.setItem('sw_tut_v1_2', '1');

function drain(max) {
  let n = 0; max = max || 40000;
  while (timers.length && n++ < max) { const f = timers.shift(); f(); }
  if (n >= max) throw new Error('timers not converging');
}

function uidOf(c) { return c ? c.uid : null; }

function dealSnap(S) {
  const comm = S.community;
  return {
    round: S.round, phase: S.phaseLabel, rule: S.phaseRule, hidden: !!S.phaseHidden,
    deckTop: S.deck.slice(0, 16).map(uidOf),
    players: S.players.map(p => [uidOf(p.open), uidOf(p.hole)]),
    community: {
      past: (comm.past || []).map(uidOf),
      present: uidOf(comm.present),
      future: uidOf(comm.future)
    },
    order: S.order.slice(),
    turn: S.turn,
    pot: S.pot
  };
}

function showdownSnap(S, sd) {
  return {
    phase: sd.phase, rule: sd.rule, hidden: !!sd.hidden,
    winners: (sd.meta && sd.meta.winners) ? sd.meta.winners.slice() : sd.rows.filter(x => x.win).map(x => x.pl.idx),
    rows: sd.rows.map(x => ({
      idx: x.pl.idx, kind: x.r.kind, power: x.r.power, powerText: x.r.powerText,
      win: !!x.win, note: x.note || ''
    })),
    chips: S.players.map(p => p.chips),
    carry: S.carry, pot: S.pot, round: S.round, outcome: S.outcome || ''
  };
}

function historySnap(S) {
  return S.history.map(e => e.kind === 'action'
    ? ['action', e.who, e.action, e.why || '']
    : [e.kind, e.text || '', e.detail || '']);
}

function runCase(mode, players, seed) {
  els['modal'] = makeEl('div'); els['modal'].style.display = 'none';
  els['actions'] = makeEl('div');
  els['log'] = makeEl('div');
  timers.length = 0;
  global.location = { search: '?seed=' + seed };
  G.startGame(mode, players);
  const T = { mode: mode, players: players, seed: seed, rounds: [], history: [], final: null };
  let lastRound = 0, lastSd = null, steps = 0;
  while (steps++ < 20000) {
    drain();
    const S = G.state();
    if (!S) break;
    if (S.round !== lastRound) {
      lastRound = S.round;
      T.rounds.push(dealSnap(S));
    }
    if (S.lastShowdown && S.lastShowdown !== lastSd) {
      lastSd = S.lastShowdown;
      const rd = T.rounds[T.rounds.length - 1];
      if (rd) rd.showdown = showdownSnap(S, lastSd);
    }
    const modal = els['modal'];
    if (modal.style.display === 'flex' && modal.children.length) {
      const foot = modal.children[0].children[2];
      const btn = foot.children[0];
      if (!btn) throw new Error('modal without button');
      const label = btn.textContent;
      btn.onclick();
      if (label === '再来一局') break;
      continue;
    }
    const acts = els['actions'];
    if (!acts || !acts.children.length) { if (!timers.length) break; else continue; }
    const btn = acts.children.find(b => !b.disabled && /跟注/.test(b.textContent))
      || acts.children.find(b => !b.disabled && /梭哈/.test(b.textContent))
      || acts.children.find(b => !b.disabled && /弃牌/.test(b.textContent));
    if (!btn) { if (!timers.length) break; else continue; }
    btn.onclick();
  }
  const S = G.state();
  T.history = historySnap(S);
  let won = false;
  if (S.modeId === 1) {
    const monkey = S.players[S.monkeyIdx];
    won = S.outcome ? S.outcome === 'win' : S.players[0].chips > monkey.chips;
  } else {
    const rank = S.players.slice().sort((a, b) => b.chips - a.chips);
    won = !!(rank[0] && rank[0].idx === 0);
  }
  T.final = {
    chips: S.players.map(p => p.chips), round: S.round, won: won,
    outcome: S.outcome || '', bestRoundScore: S.bestRoundScore || 0, seed: S.seed
  };
  return T;
}

const CASES = [];
for (const mode of [1, 2]) {
  for (const players of [2, 3, 4]) {
    for (const seed of [1, 7, 20260101]) CASES.push([mode, players, seed]);
  }
}

const out = { cases: CASES.map(c => runCase(c[0], c[1], c[2])) };
fs.writeFileSync(OUT, JSON.stringify(out));
console.log('wrote', OUT, 'cases:', out.cases.length,
  'rounds:', out.cases.reduce((a, c) => a + c.rounds.length, 0));
