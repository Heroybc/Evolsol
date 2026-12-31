/* Evolsola Web 容器适配层（由 tools/pack_web.py 注入到 build/web/index.html）
 *
 * 解决：B站 App 内 Toy 容器（iframe / 沉浸态 / 竖屏）里 window.innerWidth/innerHeight 与
 * 实际可见区不一致，Godot 按 window 尺寸铺 canvas 时内容会被裁到屏幕外。
 *
 * 做法：加载官方 Toy JS SDK，读取 toy.getContainerState() / onContainerChange 的
 *       viewport（CSS px）与 safeArea；当可见区比 window 小时，把 window.innerWidth /
 *       innerHeight 覆盖为可见区尺寸，并给根元素定宽定高，Godot 的 canvas 轮询
 *       innerWidth/innerHeight 后会自动重设 canvas 与触发 size_changed。
 *
 * 暴露给 Godot（JavaScriptBridge.eval）：
 *   window.__EVOL_CSS()      -> [cssW, cssH]（有效 CSS 像素尺寸）
 *   window.__EVOL_SAFE_TOP   -> CSS px（App 容器安全区顶部；不在 App 内为 -1）
 *   window.__EVOL_SAFE_BOTTOM-> CSS px（App 容器安全区底部；不在 App 内为 -1）
 */
(function () {
  var W = window;
  var D = document;
  var st = { w: 0, h: 0, top: -1, bottom: -1, app: false };
  var eff = { w: 0, h: 0 };
  var installed = false;
  var dispatching = false;

  function desc(o, k) {
    try { return Object.getOwnPropertyDescriptor(o, k); } catch (e) { return null; }
  }
  var dw = desc(W, 'innerWidth') || desc(Object.getPrototypeOf(W), 'innerWidth');
  var dh = desc(W, 'innerHeight') || desc(Object.getPrototypeOf(W), 'innerHeight');
  function rawW() { try { return dw && dw.get ? dw.get.call(W) : W.innerWidth; } catch (e) { return W.innerWidth; } }
  function rawH() { try { return dh && dh.get ? dh.get.call(W) : W.innerHeight; } catch (e) { return W.innerHeight; } }

  function compute() {
    var w = Math.max(1, Math.round(rawW() || 0));
    var h = Math.max(1, Math.round(rawH() || 0));
    if (st.app && st.w > 0 && st.h > 0) {
      if (st.w < w) w = st.w;
      if (st.h < h) h = st.h;
    }
    return { w: w, h: h };
  }

  function install() {
    if (installed) return;
    installed = true;
    try {
      Object.defineProperty(W, 'innerWidth', { configurable: true, get: function () { return eff.w; } });
      Object.defineProperty(W, 'innerHeight', { configurable: true, get: function () { return eff.h; } });
    } catch (e) { /* 老 WebView 不支持覆盖时退化为只按根元素裁切 */ }
  }

  function apply() {
    var n = compute();
    eff.w = n.w;
    eff.h = n.h;
    try {
      var de = D.documentElement;
      if (de) {
        var smaller = n.w < Math.round(rawW()) || n.h < Math.round(rawH());
        if (smaller) {
          de.style.overflow = 'hidden';
          de.style.width = n.w + 'px';
          de.style.height = n.h + 'px';
          if (D.body) {
            D.body.style.width = n.w + 'px';
            D.body.style.height = n.h + 'px';
            D.body.style.overflow = 'hidden';
          }
        } else {
          de.style.overflow = '';
          de.style.width = '';
          de.style.height = '';
          if (D.body) {
            D.body.style.width = '';
            D.body.style.height = '';
            D.body.style.overflow = '';
          }
        }
      }
    } catch (e) { /* ignore */ }
    if (installed) {
      try {
        dispatching = true;
        W.dispatchEvent(new Event('resize'));
      } catch (e) { /* ignore */ } finally { dispatching = false; }
    }
  }

  W.__EVOL_CSS = function () { return [eff.w, eff.h]; };
  W.__EVOL_SAFE_TOP = -1;
  W.__EVOL_SAFE_BOTTOM = -1;
  W.__EVOL_APP = false;
  W.__EVOL_IMMERSIVE = false;

  function onState(s) {
    if (!s || typeof s !== 'object') return;
    var vp = s.viewport;
    var sa = s.safeArea;
    var vw = vp ? Number(vp.width) || 0 : 0;
    var vh = vp ? Number(vp.height) || 0 : 0;
    if (vw > 0 && vh > 0) {
      st.w = Math.round(vw);
      st.h = Math.round(vh);
      st.app = true;
    }
    if (st.app) {
      W.__EVOL_APP = true;
      W.__EVOL_IMMERSIVE = s.immersive === true;
    }
    if (sa && typeof sa === 'object') {
      st.top = Math.max(0, Number(sa.top) || 0);
      st.bottom = Math.max(0, Number(sa.bottom) || 0);
    }
    if (st.app) {
      W.__EVOL_SAFE_TOP = st.top;
      W.__EVOL_SAFE_BOTTOM = st.bottom;
    }
    install();
    apply();
  }

  var stopped = false;
  function bindToy() {
    var t = W.toy;
    if (!t || typeof t.getContainerState !== 'function') return false;
    try {
      if (typeof t.onContainerChange === 'function') {
        try { t.onContainerChange(onState); } catch (e) { /* ignored */ }
      }
      var p = t.getContainerState();
      if (p && typeof p.then === 'function') {
        p.then(onState, function () { stopped = true; });
      } else if (p) {
        onState(p);
      }
      return true;
    } catch (e) {
      stopped = true;
      return false;
    }
  }

  var tries = 0;
  function poll() {
    if (stopped || bindToy()) return;
    if (++tries > 80) return;
    setTimeout(poll, 200);
  }

  // 先按原生窗口尺寸跑起来；容器状态到达后再收敛到可见区
  apply();

  function start() {
    if (W.toy && typeof W.toy.getContainerState === 'function') { poll(); return; }
    try {
      var s = D.createElement('script');
      s.src = 'https://s1.hdslb.com/bfs/seed/toy/app/sdk/toy-sdk.js';
      s.async = true;
      s.onload = function () { poll(); };
      s.onerror = function () { /* 非 B站 环境/离线：保持原生尺寸 */ };
      (D.head || D.documentElement).appendChild(s);
    } catch (e) { /* ignore */ }
  }
  if (D.readyState === 'loading') {
    D.addEventListener('DOMContentLoaded', start);
  } else {
    start();
  }

  // 窗口自身 resize（如 App 转屏后 WebView 改尺寸）时重新取一次交集
  W.addEventListener('resize', function () {
    if (dispatching) return;
    apply();
  });

  // resizes 后重新拉一次最新容器状态（部分旧容器只在状态查询里给新 viewport）
  W.addEventListener('orientationchange', function () {
    setTimeout(function () {
      try {
        if (W.toy && typeof W.toy.getContainerState === 'function') {
          var p = W.toy.getContainerState();
          if (p && typeof p.then === 'function') p.then(onState, function () {});
        }
      } catch (e) { /* ignore */ }
    }, 300);
  });
})();
