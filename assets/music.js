/* 《衍时纪 · 朔望》—— 背景音乐
 * 两首循环曲放在 assets/audio/，用 <audio> 播；不占内存、不解析、file:// 也能放。
 * 状态：0 = 关闭，1 / 2 = 第几首（存 localStorage 'sw_music'），点按钮 0 → 1 → 2 → 0 循环。
 * 浏览器要求先有用户手势，见 arm()：首次点击/按键后才真正出声。
 * 挂到 window.Music；缺 Audio 的环境（无头测试）里全部静默降级。
 */
var Music = (function () {
  'use strict';

  var TRACKS = [
    { file: 'assets/audio/shuowang-moonrise-loop.mp3', name: '月升' },
    { file: 'assets/audio/shuowang-ascent-loop.mp3', name: '登临' }
  ];
  var VOL = 0.32;

  var els = [];
  var armed = false;

  function read() {
    try {
      var v = parseInt(localStorage.getItem('sw_music'), 10);
      if (isNaN(v) || v < 0 || v > TRACKS.length) return 0;
      return v;
    } catch (e) { return 0; }
  }
  function write(v) { try { localStorage.setItem('sw_music', String(v)); } catch (e) { } }

  function ensure() {
    if (els.length) return true;
    if (typeof Audio === 'undefined') return false;
    try {
      for (var i = 0; i < TRACKS.length; i++) {
        var a = new Audio();
        a.src = TRACKS[i].file;
        a.loop = true;
        a.preload = 'auto';
        a.volume = VOL;
        els.push(a);
      }
    } catch (e) { els = []; return false; }
    return true;
  }

  function stopAll() {
    for (var i = 0; i < els.length; i++) {
      try { els[i].pause(); els[i].currentTime = 0; } catch (e) { }
    }
  }

  /* 按当前状态让该响的那首响、其余停掉 */
  function apply() {
    var st = read();
    if (!st) { stopAll(); return st; }
    if (!ensure()) return st;
    for (var i = 0; i < els.length; i++) {
      var a = els[i];
      if (i === st - 1) {
        if (a.paused) {
          var p = a.play();
          /* 被自动播放策略拒绝时静默等待下一次手势 */
          if (p && typeof p.catch === 'function') p.catch(function () { });
        }
      } else if (!a.paused) {
        a.pause();
        a.currentTime = 0;
      }
    }
    return st;
  }

  function cycle() {
    write((read() + 1) % (TRACKS.length + 1));
    return apply();
  }

  /* 首次手势后补播一次（页面刚加载时 play() 会被拒） */
  function arm() {
    if (armed) return;
    if (typeof document === 'undefined' || !document.addEventListener) return;
    armed = true;
    var go = function () {
      apply();
      document.removeEventListener('pointerdown', go);
      document.removeEventListener('touchstart', go);
      document.removeEventListener('keydown', go);
    };
    document.addEventListener('pointerdown', go);
    document.addEventListener('touchstart', go);
    document.addEventListener('keydown', go);
  }

  /* ---- 图标：线描，跟界面细描边一致 ---- */
  var SVG = 'viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"';
  var NOTE = '<path d="M9 17.5V6.2l9.5-1.9v11.3"/><circle cx="6.6" cy="17.6" r="2.5"/>' +
    '<circle cx="16.1" cy="15.7" r="2.5"/>';
  var SLASH = '<path d="M4.5 19.5L19.5 4.5"/>';

  function icon(st) {
    return '<svg class="ico" ' + SVG + '>' + NOTE + (st ? '' : SLASH) + '</svg>' +
      (st ? '<i class="mnum">' + st + '</i>' : '');
  }

  return {
    TRACKS: TRACKS,
    state: read,
    cycle: cycle,
    apply: apply,
    arm: arm,
    icon: icon,
    name: function (st) { return (st >= 1 && st <= TRACKS.length) ? TRACKS[st - 1].name : ''; },
    /* 面板 / 按钮统一的文案 */
    title: function (st) {
      if (!st) return '背景音乐：关（点击播放）';
      return '背景音乐：' + this.name(st) + '（点击切下一首 / 关）';
    }
  };
})();

/* 页面一加载就挂上「首次手势补播」的钩子 */
if (typeof window !== 'undefined' && window.Music) window.Music.arm();
