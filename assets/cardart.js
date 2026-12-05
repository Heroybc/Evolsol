// 卡牌插画映射：卡名 → 插画路径（由 art/cards/final 导出，320×320 JPG）
// 画风：剪纸叠层；四季主色与 styles.css 的 .card.s-* 边框色一致。
// 用 JPG 而非 WebP：Toy 跑在 APP / 微信内置 WebView 里，老版本对 WebP 支持不保证；
// JPG 36 张共 668KB（WebP 是 338KB），多 330KB 换零兼容风险，值。
// 生成方式见 art/cards/PROMPT.md。
(function (root) {
  'use strict';
  var ART = {
    '立春': 'c01', '雨水': 'c02', '惊蛰': 'c03', '春分': 'c04', '清明': 'c05', '谷雨': 'c06',
    '立夏': 'c07', '小满': 'c08', '芒种': 'c09', '夏至': 'c10', '小暑': 'c11', '大暑': 'c12',
    '立秋': 'c13', '处暑': 'c14', '白露': 'c15', '秋分': 'c16', '寒露': 'c17', '霜降': 'c18',
    '立冬': 'c19', '小雪': 'c20', '大雪': 'c21', '冬至': 'c22', '小寒': 'c23', '大寒': 'c24',
    '春节': 'c25', '元宵': 'c26', '社日': 'c27', '上巳': 'c28', '端午': 'c29', '七夕': 'c30',
    '中元': 'c31', '中秋': 'c32', '重阳': 'c33', '下元': 'c34', '腊八': 'c35', '除夕': 'c36'
  };

  /** 取某张牌的插画路径；没有则返回空串（调用方据此决定是否渲染插画层） */
  function cardArt(name) {
    var id = ART[name];
    return id ? 'assets/cards/' + id + '.jpg' : '';
  }

  /**
   * 往牌面元素里插入插画层。插画用 background-image 而不是 <img>：
   * 1) 不参与无障碍朗读（牌名已有文字），2) 加载失败时自动退化为纯色底，不留碎图标。
   */
  function attachArt(el, name) {
    var src = cardArt(name);
    if (!src) return;
    var art = document.createElement('div');
    art.className = 'c-art';
    art.style.backgroundImage = 'url("' + src + '")';
    el.insertBefore(art, el.firstChild);
    el.classList.add('has-art');
  }

  root.CardArt = { cardArt: cardArt, attachArt: attachArt, ART: ART };
})(window);
