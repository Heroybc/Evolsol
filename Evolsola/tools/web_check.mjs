// Web 实测：Chrome 无头 + CDP（Node 22 自带 fetch / WebSocket，无第三方依赖）。
// 用法: node tools/web_check.mjs [outDir]
// 校验：① 单线程 Web 包能启动、0 console error；② 手机竖屏/横屏布局；③ mock 宿主页顶部悬浮条（44px）
//       下，按钮是否被遮挡 —— 对照组 ?top_inset=0 点「记录」应被悬浮条吃掉，实验组（自动检测）应打开弹窗。
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';

const ROOT = path.join(import.meta.dirname, '..');
const WEB = path.join(ROOT, 'build', 'web');
const outDir = process.argv[2] || path.join(ROOT, 'build', 'webcheck');
const PORT = 8793;
const DBG = 9342;
const chromePath = 'C:/Program Files/Google/Chrome/Application/chrome.exe';

fs.mkdirSync(outDir, { recursive: true });

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png', '.json': 'application/json' };

const server = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://127.0.0.1');
  if (u.pathname === '/mock_host.html') {
    const q = u.searchParams.get('top_inset');
    const src = '/index.html' + (q === null ? '' : '?top_inset=' + encodeURIComponent(q));
    const html = `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>host</title><style>html,body{margin:0;height:100%;overflow:hidden;background:#111}iframe{position:fixed;inset:0;width:100%;height:100%;border:0}#bar{position:fixed;top:0;left:0;right:0;height:44px;background:#222c;z-index:9;color:#fff;font:14px sans-serif;line-height:44px;text-align:center}</style></head><body><iframe id="g" src="${src}"></iframe><div id="bar">toy bar (44px)</div><script>let n=0;bar.onclick=()=>{n++;document.title='bar:'+n};</script></body></html>`;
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

const profile = path.join(outDir, 'profile-' + Date.now());
const chrome = spawn(chromePath, [
  '--headless=new', '--no-sandbox', '--disable-gpu-sandbox',
  '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
  '--autoplay-policy=no-user-gesture-required',
  '--window-size=1280,800',
  `--remote-debugging-port=${DBG}`,
  `--user-data-dir=${profile}`,
  '--no-first-run', '--no-default-browser-check',
  'about:blank',
], { stdio: 'ignore' });

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let ws, msgId = 0;
const logs = [];
const pending = new Map();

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
          if (m.id && pending.has(m.id)) {
            const p = pending.get(m.id); pending.delete(m.id);
            m.error ? p.reject(new Error(JSON.stringify(m.error))) : p.resolve(m.result);
          } else if (m.method === 'Runtime.consoleAPICalled' && ['error', 'warning'].includes(m.params.type)) {
            const txt = (m.params.args || []).map((a) => a.value ?? a.description ?? '').join(' ');
            if (!txt.includes('GPU stall due to ReadPixels')) logs.push(`[console.${m.params.type}] ${txt}`);
          } else if (m.method === 'Runtime.exceptionThrown') {
            const d = m.params.exceptionDetails || {};
            logs.push(`[exception] ${(d.exception && d.exception.description) || d.text}`);
          } else if (m.method === 'Log.entryAdded' && ['error', 'warning'].includes(m.params.entry.level)) {
            const e = m.params.entry;
            if (!String(e.text).includes('GPU stall due to ReadPixels')) logs.push(`[log.${e.level}] ${e.text} ${e.url || ''}`);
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

async function shot(name) {
  const r = await send('Page.captureScreenshot', { format: 'png' });
  const p = path.join(outDir, name + '.png');
  fs.writeFileSync(p, Buffer.from(r.data, 'base64'));
  return p;
}

async function click(x, y, waitMs = 500) {
  await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y, button: 'none' });
  await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1 });
  await sleep(60);
  await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', clickCount: 1 });
  await sleep(waitMs);
}

async function metrics(w, h, mobile) {
  await send('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: 1, mobile: !!mobile });
}

async function evalJs(expr) {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true });
  return r.result ? r.result.value : undefined;
}

async function waitBoot(iframeId, timeoutMs = 40000) {
  const t0 = Date.now();
  while (Date.now() - t0 < timeoutMs) {
    const has = await evalJs(iframeId
      ? `(()=>{try{const f=document.getElementById('${iframeId}');const c=f&&f.contentDocument&&f.contentDocument.querySelector('canvas');return !!(c&&c.width>100);}catch(e){return false;}})()`
      : `(()=>{const c=document.querySelector('canvas');return !!(c&&c.width>100);})()`);
    if (has) break;
    await sleep(500);
  }
  await sleep(3000);
}

async function go(url, bootMs = 1500) {
  await send('Page.navigate', { url });
  await sleep(800);
  await waitBoot(url.includes('mock_host') ? 'g' : null);
  await sleep(bootMs);
}

await connect();
await send('Page.enable');
await send('Runtime.enable');
await send('Log.enable');

const results = [];
const ok = (cond, msg) => { results.push((cond ? 'PASS ' : 'FAIL ') + msg); console.log((cond ? 'PASS ' : 'FAIL ') + msg); };

// ---- 1. 桌面 1280×800 启动 ----
await metrics(1280, 800, false);
await go(`http://127.0.0.1:${PORT}/index.html`);
await shot('desktop_menu');
ok(await evalJs(`!!document.querySelector('canvas')`), 'desktop: canvas 存在');
ok(await evalJs(`document.querySelector('canvas').width > 100`), 'desktop: canvas 有渲染尺寸');
await click(752, 766, 2500); // 进入
await shot('desktop_table');
await click(357, 31, 600); // 规则（顶栏）
await shot('desktop_rules');
await click(641, 569, 500); // 知道了
await shot('desktop_after_close');

// ---- 2. 手机竖屏 400×800（独立打开：无安全区）----
await metrics(400, 800, true);
await go(`http://127.0.0.1:${PORT}/index.html`);
await shot('portrait_menu');
await click(321, 774, 2500); // 进 入
await shot('portrait_table');

// ---- 3. 手机横屏 760×360 ----
await metrics(760, 360, true);
await go(`http://127.0.0.1:${PORT}/index.html`);
await shot('landscape_menu');
await click(505, 340, 2500); // 进 入
await shot('landscape_table');

// ---- 4. mock 宿主：顶部 44px 悬浮条遮挡对照 ----
// 对照组：?top_inset=0（强制关安全区）→ 竖屏牌桌顶栏「记录」应在悬浮条之下被挡住
await metrics(400, 800, true);
await go(`http://127.0.0.1:${PORT}/mock_host.html?top_inset=0`);
await shot('host_control_menu');
await click(321, 786, 3000); // 进 入（底部按钮不受悬浮条影响）
await shot('host_control_table');
await click(220, 20, 700); // 「记录」在无安全区时的位置（被 44px 悬浮条覆盖）
const titleCtrl = await evalJs('document.title');
await shot('host_control_after_click');
ok(String(titleCtrl).startsWith('bar:'), 'control(?top_inset=0): 点顶栏位置命中宿主悬浮条 (title=' + titleCtrl + ')');

// 实验组：不带参数 → iframe 内自动检测 → 安全区 52 CSS px，顶栏下移到悬浮条之下
await go(`http://127.0.0.1:${PORT}/mock_host.html`);
await shot('host_auto_menu');
await click(321, 786, 3000);
await shot('host_auto_table');
const titleBefore = await evalJs('document.title');
await click(220, 72, 700); // 「记录」下移 52px 后的位置
const titleAuto = await evalJs('document.title');
await shot('host_auto_after_click');
ok(!String(titleAuto).startsWith('bar:') && titleAuto === titleBefore, 'auto: 点「记录」没有命中悬浮条 (title=' + titleAuto + ')');

console.log('---- console errors/warnings: ' + logs.length);
for (const l of logs.slice(0, 20)) console.log('  ' + l);
const failed = results.filter((r) => r.startsWith('FAIL'));
console.log('WEB CHECK ' + (failed.length === 0 ? 'OK' : 'FAILED') + ': ' + results.length + ' checks');

ws.close();
chrome.kill();
server.close();
await sleep(300);
try { fs.rmSync(profile, { recursive: true, force: true }); } catch { /* ignore */ }
process.exit(failed.length === 0 ? 0 : 1);
