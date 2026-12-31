// B站 App 容器模拟：窗口比可见区大时（iframe 980 宽、容器 viewport 390×844），
// 验证 tools/web_adapter.js 能把 innerWidth/innerHeight 收敛到容器可见区、canvas 不超出屏幕。
// 用法: node tools/web_app_check.mjs [outDir]
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';

const ROOT = path.join(import.meta.dirname, '..');
const WEB = path.join(ROOT, 'build', 'web');
const outDir = process.argv[2] || path.join(ROOT, 'build', 'webcheck');
const PORT = 8797;
const DBG = 9347;
const chromePath = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
fs.mkdirSync(outDir, { recursive: true });

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png', '.json': 'application/json' };

// 外层：390×844 手机；iframe 故意做成 980 宽（模拟 App 里窗口比可见区宽）
const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://127.0.0.1');
  if (u.pathname === '/app_host.html') {
    const w = u.searchParams.get('w') || '980';
    const h = u.searchParams.get('h') || '844';
    const html = `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>app-host</title><style>html,body{margin:0;height:100%;overflow:hidden;background:#ff00ff}iframe{position:absolute;left:0;top:0;width:${w}px;height:${h}px;border:0}</style></head><body><iframe id="g" src="/index.html"></iframe></body></html>`;
    res.writeHead(200, { 'Content-Type': MIME['.html'] });
    res.end(html);
    return;
  }
  const p = path.join(WEB, u.pathname === '/' ? 'index.html' : u.pathname);
  if (!p.startsWith(WEB) || !fs.existsSync(p)) { res.writeHead(404); res.end('nf'); return; }
  res.writeHead(200, { 'Content-Type': MIME[path.extname(p)] || 'application/octet-stream' });
  fs.createReadStream(p).pipe(res);
});
await new Promise((ok) => server.listen(PORT, '127.0.0.1', ok));

const profile = path.join(outDir, 'appprof-' + Date.now());
const chrome = spawn(chromePath, [
  '--headless=new', '--no-sandbox', '--disable-gpu-sandbox',
  '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
  '--autoplay-policy=no-user-gesture-required',
  '--window-size=390,844',
  `--remote-debugging-port=${DBG}`,
  `--user-data-dir=${profile}`,
  '--no-first-run', '--no-default-browser-check',
  'about:blank',
], { stdio: 'ignore' });

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let ws, msgId = 0;
const pending = new Map();
const consoleLogs = [];
async function connect() {
  for (let i = 0; i < 80; i++) {
    try {
      const list = await (await fetch(`http://127.0.0.1:${DBG}/json/list`)).json();
      const page = list.find((t) => t.type === 'page');
      if (page && page.webSocketDebuggerUrl) {
        ws = new WebSocket(page.webSocketDebuggerUrl);
        await new Promise((ok, err) => { ws.onopen = ok; ws.onerror = err; });
        ws.onmessage = (ev) => {
          const m = JSON.parse(ev.data);
          if (m.method === 'Runtime.consoleAPICalled' && (m.params.type === 'error')) { consoleLogs.push(m.params.args.map(a=>a.value||a.description||'').join(' ').slice(0,300)); }
          if (m.method === 'Runtime.exceptionThrown') { consoleLogs.push('EXC ' + JSON.stringify(m.params.exceptionDetails).slice(0,400)); }
          if (m.id && pending.has(m.id)) {
            const p = pending.get(m.id); pending.delete(m.id);
            m.error ? p.reject(new Error(JSON.stringify(m.error))) : p.resolve(m.result);
          }
        };
        return;
      }
    } catch { /* retry */ }
    await sleep(300);
  }
  throw new Error('CDP connect failed');
}
const send = (method, params = {}) => new Promise((resolve, reject) => {
  const id = ++msgId; pending.set(id, { resolve, reject });
  ws.send(JSON.stringify({ id, method, params }));
});
const evalJs = async (expr) => {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true });
  return r.result ? r.result.value : undefined;
};
async function shot(name) {
  const r = await send('Page.captureScreenshot', { format: 'png' });
  fs.writeFileSync(path.join(outDir, name + '.png'), Buffer.from(r.data, 'base64'));
}
async function metrics(w, h, dpr = 2) {
  await send('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: dpr, mobile: true });
  await send('Emulation.setTouchEmulationEnabled', { enabled: true });
}

await connect();
await send('Page.enable');
await send('Runtime.enable');

const results = [];
const ok = (cond, msg) => { results.push((cond ? 'PASS ' : 'FAIL ') + msg); console.log((cond ? 'PASS ' : 'FAIL ') + msg); };

async function runCase(name, opts) {
  const { outerW, outerH, frameW, frameH, viewport, safeArea, tap, immersive = true, dpr = 2 } = opts;
  const state = { deviceType: 'phone', viewport, orientation: viewport.width >= viewport.height ? 'landscape' : 'portrait', immersive, safeArea };
  await metrics(outerW, outerH, dpr);
  await send('Page.addScriptToEvaluateOnNewDocument', {
    source: `(function(){try{if(window.top===window.self)return;var s=${JSON.stringify(state)};window.toy={getContainerState:function(){return Promise.resolve(JSON.parse(JSON.stringify(s)));},onContainerChange:function(cb){setTimeout(function(){cb(JSON.parse(JSON.stringify(s)));},40);return function(){};}};}catch(e){}})();`,
  });
  await send('Page.navigate', { url: `http://127.0.0.1:${PORT}/app_host.html?w=${frameW}&h=${frameH}` });
  // 等 canvas 出现
  let booted = false;
  for (let i = 0; i < 70 && !booted; i++) {
    await sleep(500);
    booted = await evalJs(`(()=>{try{const f=document.getElementById('g');const c=f.contentDocument.querySelector('canvas');return !!(c&&c.width>100);}catch(e){return false;}})()`);
  }
  await sleep(4000);
  const info = await evalJs(`(()=>{try{const f=document.getElementById('g');const w=f.contentWindow;const d=f.contentDocument;const c=d.querySelector('canvas');const r=c.getBoundingClientRect();let maxRight=0,worst='';d.querySelectorAll('*').forEach(function(e){var b=e.getBoundingClientRect();if(b.width>0&&b.right>maxRight){maxRight=b.right;worst=e.tagName+'#'+e.id;}});return {inner:w.innerWidth+'x'+w.innerHeight,canvas:c.width+'x'+c.height,rect:Math.round(r.width)+'x'+Math.round(r.height)+'@'+Math.round(r.left)+','+Math.round(r.top),maxRight:Math.round(maxRight),worst:worst,css:(w.__EVOL_CSS?w.__EVOL_CSS().join('x'):'?'),safe:[w.__EVOL_SAFE_TOP,w.__EVOL_SAFE_BOTTOM].join('/'),app:w.__EVOL_APP,ins:Array.isArray(w.__EVOL_INSETS)?w.__EVOL_INSETS.map(Math.round).join('/'):String(w.__EVOL_INSETS)};}catch(e){return {err:String(e)};}})()`);
  console.log(`[${name}]`, JSON.stringify(info)); if (consoleLogs.length) { console.log('CONSOLE: ' + consoleLogs.slice(-4).join(' | ')); consoleLogs.length = 0; }
  await shot(name + '_menu');
  const visW = Math.min(frameW, viewport.width);
  ok(booted, `${name}: canvas 已启动`);
  ok(String(info.inner) === `${visW}x${Math.min(frameH, viewport.height)}`, `${name}: inner 收敛到可见区 (${info.inner})`);
  ok(parseInt(String(info.rect).split('x')[0], 10) <= visW + 1, `${name}: canvas 渲染宽度不超出可见区 (${info.rect})`);
  ok(Number(info.maxRight) <= visW + 1, `${name}: 没有任何内容画到可见区右侧 (maxRight=${info.maxRight} ${info.worst})`);
  const topIns = Array.isArray(info.rawIns) ? Number(info.rawIns[0]) : parseFloat(String(info.ins).split('/')[0]);
  ok(Number.isFinite(topIns) && topIns > 0, `${name}: 顶部安全区 inset 生效 (top=${topIns})`);
  if (!immersive && viewport.height >= viewport.width) {
    ok(topIns >= 85, `${name}: 非沉浸竖屏 safeArea.top=0 时顶部避让胶囊 >=85 逻辑像素 (got ${topIns})`);
  }
  if (tap) {
    const r = info.rect.split('@')[1].split(',');
    const x = Number(r[0]) + tap.x, y = Number(r[1]) + tap.y;
    await send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] });
    await sleep(50);
    await send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await sleep(2500);
    await shot(name + '_after');
  }
}

// 案例 1：App 竖屏，窗口 980 宽 > 可见区 390×844（顶部安全区 44、底部 30）
await runCase('app_980_to_390', { outerW: 390, outerH: 844, frameW: 980, frameH: 844, viewport: { width: 390, height: 844 }, safeArea: { top: 44, right: 0, bottom: 30, left: 0 }, tap: { x: 191, y: 758 } });
// 案例 2：窗口 390×844，但容器可见区只有 390×420（下方被评论区/互动条占掉）
await runCase('app_h844_to_420', { outerW: 390, outerH: 844, frameW: 390, frameH: 844, viewport: { width: 390, height: 420 }, safeArea: { top: 44, right: 0, bottom: 0, left: 0 }, tap: { x: 185, y: 295 } });
// 案例 3：用户真机场景——非沉浸竖屏、safeArea.top=0（胶囊仍盖在 WebView 上）、iframe 980 宽于可见区 411
await runCase('app_nonimmersive_411', { outerW: 411, outerH: 914, frameW: 980, frameH: 914, viewport: { width: 411, height: 800 }, safeArea: { top: 0, right: 0, bottom: 0, left: 0 }, immersive: false, dpr: 2.7 });

const failed = results.filter((r) => r.startsWith('FAIL'));
console.log('WEB APP CHECK ' + (failed.length === 0 ? 'OK' : 'FAILED') + ': ' + results.length + ' checks');
ws.close();
chrome.kill();
server.close();
await sleep(300);
try { fs.rmSync(profile, { recursive: true, force: true }); } catch { /* ignore */ }
process.exit(failed.length === 0 ? 0 : 1);
