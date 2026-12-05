// 36 张卡牌插画题材清单（24 节气 + 12 节日）
// 与 assets/data.js 的 window.DECKS.mode1 顺序、名称、季节一一对应。
// 画风：剪纸叠层（定稿），每张只放 2-3 个主体、留白加大，适应 92x72px 的实际插画区。
// 四季主色对齐 styles.css 的 .card.s-spring / s-summer / s-autumn / s-winter / .festival 边框色。

const STYLE_HEAD = 'Flat layered paper-cut illustration, square 1:1.';
const STYLE_TAIL = 'Stacked flat paper cutouts, each layer a solid flat color with a soft subtle shadow separating it from the layer below. The subject is large and fills about two thirds of the frame, placed exactly in the center with equal margin on all four sides. Only two or three simple bold silhouettes, no extra decoration. No ground strip, no rolling hills, no distant mountains, no horizon line, no landscape background. No gradients, no paper texture, no outlines, no fine detail. No text, no letters, no numbers, no watermark, no logo, no border, no frame.';

const SEASONS = {
  春: { bg: 'Solid pale cream background.', palette: 'sage green, cream, warm yellow, deep teal' },
  夏: { bg: 'Solid pale warm pink-cream background.', palette: 'brick red, coral, deep green, cream' },
  秋: { bg: 'Solid pale warm yellow-cream background.', palette: 'golden amber, rust orange, deep brown, cream' },
  冬: { bg: 'Solid pale cool blue-white background.', palette: 'slate blue, ice blue, deep navy, cream' },
  节日: { bg: 'Solid pale warm gold-cream background.', palette: 'gold, vermilion red, cream, deep teal' }
};

// subject: 画面主体（英文，2-3 个元素）
const CARDS = [
  // ---- 24 节气 ----
  { name: '立春', season: '春', type: '节气', subject: 'Chinese solar term "Lichun", start of spring: one large swallow in flight with a sprig of yellow winter jasmine' },
  { name: '雨水', season: '春', type: '节气', subject: 'Chinese solar term "Yushui", rain water: one open oil-paper umbrella tilted under a few slanted falling raindrops' },
  { name: '惊蛰', season: '春', type: '节气', subject: 'Chinese solar term "Jingzhe", awakening of insects: one bold lightning bolt above a single sprout breaking out of the soil' },
  { name: '春分', season: '春', type: '节气', subject: 'Chinese solar term "Chunfen", spring equinox: one egg standing upright, balanced between a half sun and a half moon' },
  { name: '清明', season: '春', type: '节气', subject: 'Chinese solar term "Qingming", clear and bright: one large paper kite with a long tail flying beside a willow branch' },
  { name: '谷雨', season: '春', type: '节气', subject: 'Chinese solar term "Guyu", grain rain: one large blooming peony flower with a few falling raindrops' },
  { name: '立夏', season: '夏', type: '节气', subject: 'Chinese solar term "Lixia", start of summer: one branch of red cherries with a few leaves' },
  { name: '小满', season: '夏', type: '节气', subject: 'Chinese solar term "Xiaoman", grain buds: two plump half-ripe wheat ears' },
  { name: '芒种', season: '夏', type: '节气', subject: 'Chinese solar term "Mangzhong", grain in ear: two large ripe wheat ears crossing each other' },
  { name: '夏至', season: '夏', type: '节气', subject: 'Chinese solar term "Xiazhi", summer solstice: a large sun above two round lotus leaves' },
  { name: '小暑', season: '夏', type: '节气', subject: 'Chinese solar term "Xiaoshu", minor heat: bamboo leaves with a few glowing fireflies as small dots' },
  { name: '大暑', season: '夏', type: '节气', subject: 'Chinese solar term "Dashu", major heat: one large blooming lotus flower with a lotus seed pod' },
  { name: '立秋', season: '秋', type: '节气', subject: 'Chinese solar term "Liqiu", start of autumn: a few falling parasol-tree leaves' },
  { name: '处暑', season: '秋', type: '节气', subject: 'Chinese solar term "Chushu", end of heat: one heavy ripe rice ear bending over' },
  { name: '白露', season: '秋', type: '节气', subject: 'Chinese solar term "Bailu", white dew: reeds with a few round dew drops' },
  { name: '秋分', season: '秋', type: '节气', subject: 'Chinese solar term "Qiufen", autumn equinox: a branch of osmanthus flowers below a full moon' },
  { name: '寒露', season: '秋', type: '节气', subject: 'Chinese solar term "Hanlu", cold dew: one large chrysanthemum flower with a few dew drops' },
  { name: '霜降', season: '秋', type: '节气', subject: 'Chinese solar term "Shuangjiang", frost descent: two persimmons hanging on a bare branch' },
  { name: '立冬', season: '冬', type: '节气', subject: 'Chinese solar term "Lidong", start of winter: a bare leafless tree branch with one bird nest' },
  { name: '小雪', season: '冬', type: '节气', subject: 'Chinese solar term "Xiaoxue", minor snow: a bare branch with a few small snowflakes' },
  { name: '大雪', season: '冬', type: '节气', subject: 'Chinese solar term "Daxue", major snow: a pine branch weighed down by a thick layer of snow' },
  { name: '冬至', season: '冬', type: '节气', subject: 'Chinese solar term "Dongzhi", winter solstice: a bowl of dumplings beside a branch of plum blossom' },
  { name: '小寒', season: '冬', type: '节气', subject: 'Chinese solar term "Xiaohan", minor cold: a branch of wintersweet flowers with hanging icicles' },
  { name: '大寒', season: '冬', type: '节气', subject: 'Chinese solar term "Dahan", major cold: one large snow-covered pine tree with thick snow on its branches' },
  // ---- 12 节日 ----
  { name: '春节', season: '节日', type: '节日', subject: 'Chinese festival "Chunjie", Spring Festival: one large red lantern with a string of firecrackers' },
  { name: '元宵', season: '节日', type: '节日', subject: 'Chinese festival "Yuanxiao", Lantern Festival: one decorative paper lantern beside a bowl of round glutinous rice balls' },
  { name: '社日', season: '节日', type: '节日', subject: 'Chinese festival "Sheri", spring earth-worship festival: one wine jar with ears of grain beside it' },
  { name: '上巳', season: '节日', type: '节日', subject: 'Chinese festival "Shangsi", spring waterside festival: a winding stream with one floating wine cup' },
  { name: '端午', season: '节日', type: '节日', subject: 'Chinese festival "Duanwu", Dragon Boat Festival: one bamboo-leaf wrapped zongzi rice dumpling beside mugwort leaves' },
  { name: '七夕', season: '节日', type: '节日', subject: 'Chinese festival "Qixi", Double Seventh: two magpies facing each other across a band of stars' },
  { name: '中元', season: '节日', type: '节日', subject: 'Chinese festival "Zhongyuan", Ghost Festival: one lotus-shaped river lantern floating on water' },
  { name: '中秋', season: '节日', type: '节日', subject: 'Chinese festival "Zhongqiu", Mid-Autumn: a large full moon with a jade rabbit silhouette' },
  { name: '重阳', season: '节日', type: '节日', subject: 'Chinese festival "Chongyang", Double Ninth: chrysanthemum flowers in front of a mountain peak' },
  { name: '下元', season: '节日', type: '节日', subject: 'Chinese festival "Xiayuan", lower yuan festival: one small water lantern floating on a calm river' },
  { name: '腊八', season: '节日', type: '节日', subject: 'Chinese festival "Laba", Laba porridge festival: one bowl of eight-treasure congee with a garlic bulb' },
  { name: '除夕', season: '节日', type: '节日', subject: 'Chinese festival "Chuxi", New Year\'s Eve: one lit candle beside a round paper-cut window decoration' }
];

function buildPrompt(card) {
  const s = SEASONS[card.season];
  return [STYLE_HEAD, card.subject + '.', s.bg, 'Limited flat palette: ' + s.palette + '.', STYLE_TAIL].join(' ');
}

module.exports = { CARDS, SEASONS, STYLE_HEAD, STYLE_TAIL, buildPrompt };
