// 批量创建卡牌插画节点（仅保存草稿，不提交）
// 用法：node art/cards/gen_nodes.js <输出json> [卡名,卡名,...]
const { execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const { CARDS, buildPrompt } = require('./manifest.js');

const PROJECT = 'a3f2e73e-704e-46d6-b922-2a6682828a8c';
// 风格锚点：立夏樱桃（单主体、无地面无远山、留白充足），避免锚点内容泄漏
const STYLE_REF = process.env.STYLE_REF || 'node:node_nzv3mm5te1';
const MODEL = process.env.MODEL || 'seedream_5.5';
// REF_MODE: none = 纯 t2i 靠提示词统一；ref = i2i 引用风格锚点
const REF_MODE = process.env.REF_MODE || 'none';

const outFile = process.argv[2];
const only = process.argv[3] ? process.argv[3].split(',') : null;
const list = only ? CARDS.filter(c => only.includes(c.name)) : CARDS;

function run(args) {
  const r = execFileSync('dreamina-canvas', args, { encoding: 'utf8', maxBuffer: 1 << 26 });
  return JSON.parse(r);
}

const results = [];
for (const card of list) {
  const prompt = buildPrompt(card);
  const title = card.name + ' · ' + card.type;
  const mode = REF_MODE === 'ref' ? 'i2i' : 't2i';
  const args = [
    'node', 'create', 'image',
    '--project-id', PROJECT,
    '--mode', mode,
    '--model', MODEL,
    '--ratio', '1:1',
    '--resolution', '2K',
    '--count', '1',
    '--title', title,
    '--prompt', prompt,
    '--non-interactive',
    '--format', 'json'
  ];
  if (REF_MODE === 'ref') args.push('--ref', STYLE_REF);
  try {
    const j = run(args);
    const nodeId = j.data.node.nodeId;
    results.push({ name: card.name, season: card.season, type: card.type, nodeId, title, mode, prompt, ok: true });
    console.log('OK  ' + card.name + '  ' + nodeId);
  } catch (e) {
    const msg = (e.stdout || e.stderr || e.message || '').toString().slice(0, 400);
    results.push({ name: card.name, season: card.season, type: card.type, mode, ok: false, error: msg });
    console.log('ERR ' + card.name + '  ' + msg);
  }
}

fs.writeFileSync(outFile, JSON.stringify(results, null, 2), 'utf8');
console.log('saved -> ' + outFile + '  (' + results.filter(r => r.ok).length + '/' + results.length + ')');
