/* 把 HTML 版 assets/data.js + assets/engine.js 的数值表导出为 Godot 读取的 data/game_data.json。
 * JS 版保持数据单一真源：改了牌库或数值表后重新运行本脚本即可。
 * 用法: node tools/export_data.js [输出路径]
 */
const fs = require('fs');
const path = require('path');
const vm = require('vm');

const SRC = path.join(__dirname, '..', '..', 'assets');
const OUT = process.argv[2] || path.join(__dirname, '..', 'data', 'game_data.json');

const sandbox = { console, Math, Date, JSON };
sandbox.window = sandbox;
vm.createContext(sandbox);
vm.runInContext(fs.readFileSync(path.join(SRC, 'data.js'), 'utf8'), sandbox, { filename: 'data.js' });
vm.runInContext(fs.readFileSync(path.join(SRC, 'engine.js'), 'utf8'), sandbox, { filename: 'engine.js' });

const E = sandbox.Engine;
const festText = {};
for (const k of Object.keys(E.FESTIVAL_EFFECT)) festText[k] = E.FESTIVAL_EFFECT[k].text;

const out = {
  decks: sandbox.DECKS,
  score_table: E.SCORE_TABLE,
  poker_order: E.POKER_ORDER,
  rare_hands: E.RARE_HANDS,
  combo_list: E.COMBO_LIST,
  festival_text: festText
};

fs.mkdirSync(path.dirname(OUT), { recursive: true });
fs.writeFileSync(OUT, JSON.stringify(out, null, 1));
console.log('wrote', OUT, 'decks:', out.decks.mode1.length, out.decks.mode2.length,
  'combos:', out.combo_list.length, 'score rows:', Object.keys(out.score_table).length);
