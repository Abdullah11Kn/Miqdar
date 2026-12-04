// The type over the film: headlines, the dictionary entry, callouts, the viewfinder, the numbers, the features.
// Lines rise out of a mask, one after another; nothing bounces.
import { LOGO } from './logo_paths.js';
import { K, READING, lerp, seg, prog, env, ease, reading } from './anim.js';

export const h = (tag, cls, html = '', parent) => {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (html) e.innerHTML = html;
  if (parent) parent.appendChild(e);
  return e;
};
export const vis = (e, on) => { e.style.visibility = on ? 'visible' : 'hidden'; };
export const fadeEl = (e, o, tf = '') => {
  e.style.opacity = o.toFixed(3);
  vis(e, o > 0.002);
  if (tf !== null) e.style.transform = tf;
};

export function wordmark(parent, cls) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('viewBox', `0 0 ${LOGO.wordmarkWidth} ${LOGO.wordmarkHeight}`);
  svg.setAttribute('class', cls);
  const letters = LOGO.wordmarkLetters.map((d) => {
    const p = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    p.setAttribute('d', d);
    svg.appendChild(p);
    return p;
  });
  parent.appendChild(svg);
  return { svg, letters };
}

/**
 * A block of lines whose words come into focus one after another: from soft and a little low to sharp, and leave
 * the same way, upwards. No masks, so no letter is ever clipped. lines: [[className, html], ...].
 * Returns update(t, tin, tout).
 */
export function block(parent, cls, lines, stagger = 0.14) {
  const root = h('div', `block ${cls}`, '', parent);
  const rows = lines.map(([c, html]) => {
    const ln = h('div', `ln ${c}`, '', root);
    // plain text is split into words; a line with markup moves as one piece
    const parts = /</.test(html) ? [html] : html.split(/(\s+)/);
    return parts.map((p) => (/^\s+$/.test(p) ? (ln.append(p), null) : h('span', 'w', p, ln))).filter(Boolean);
  });
  const smooth = (k) => 1 - Math.pow(1 - k, 3.2);
  return (t, tin, tout) => {
    const on = t > tin && t < tout + 1.2;
    vis(root, on);
    if (!on) return;
    let n = 0;
    rows.forEach((words, i) => {
      words.forEach((w) => {
        const a = tin + i * stagger + n * 0.055;
        const kin = smooth(seg(t, a, a + 1.05));
        const b = tout + i * stagger * 0.4 + n * 0.025;
        const kout = ease.inOut(seg(t, b, b + 0.6));
        n++;
        const o = kin * (1 - kout);
        const blur = (1 - kin) * 14 + kout * 10;
        w.style.opacity = o.toFixed(3);
        w.style.filter = blur > 0.15 ? `blur(${blur.toFixed(2)}px)` : 'none';
        w.style.transform = `translateY(${((1 - kin) * 0.32 - kout * 0.22).toFixed(3)}em)`;
      });
    });
  };
}

/** A number in fixed-width digit cells, so a changing weight does not jitter. */
export function locked(parent, cls) {
  const e = h('span', `locked ${cls}`, '', parent);
  let last = null;
  return (n) => {
    const s = String(n);
    if (s === last) return;
    last = s;
    e.innerHTML = [...s].map((c) => `<span class="d">${c}</span>`).join('');
  };
}

export function createOverlay(root) {
  // ---------------- chrome: a dark scrim under the lower text, the brand and the three chapters
  const scrim = h('div', 'scrim', '', root);
  // Film: a soft vignette and fine grain over the picture, under the type.
  h('div', 'vignette', '', root);
  const grain = h('div', 'grain', '', root);
  {
    const c = document.createElement('canvas');
    c.width = c.height = 256;
    const g = c.getContext('2d');
    const img = g.createImageData(256, 256);
    let seed = 7;
    for (let i = 0; i < img.data.length; i += 4) {
      seed = (seed * 16807) % 2147483647;
      const v = (seed / 2147483647) * 255;
      img.data[i] = img.data[i + 1] = img.data[i + 2] = v;
      img.data[i + 3] = 255;
    }
    g.putImageData(img, 0, 0);
    grain.style.backgroundImage = `url(${c.toDataURL()})`;
  }
  const brand = h('div', 'brand', '', root);
  wordmark(brand, 'brand-wm');
  h('span', 'brand-ar', 'مقدار', brand);
  const rail = h('div', 'rail', '', root);
  const chapters = [['ضعه على الميزان', 'Put it on the scale'], ['صوّره', 'See it'], ['اعرف سعراته', 'Know its calories']].map(([ar, en], i) => {
    const c = h('div', 'chap', `<b>0${i + 1}</b><span class="ar">${ar}</span><span class="en">${en}</span><i><u></u></i>`, rail);
    return { c, bar: c.querySelector('u') };
  });

  // ---------------- logo act
  const intro = h('div', 'intro', '', root);
  const wm = wordmark(intro, 'intro-wm');
  const introAr = block(intro, 'intro-ar', [['ar', 'مقدار']]);
  const introTag = block(intro, 'intro-tag', [['ar', 'ضعه على الميزان. صوّره. اعرف سعراته.'], ['en', 'Put it on the scale. See it. Know its calories.']]);

  // ---------------- the word
  const word = block(root, 'word', [['ar head', 'مِقْدار']]);
  const pron = block(root, 'pron', [['en', '<em>miqdār</em>&ensp;/mɪqˈdɑːr/&ensp;<small>noun, Arabic</small>']]);
  const def = block(root, 'def', [
    ['ar', '١. الكمّية التي يُقاس بها الشيء.'],
    ['en', '1. The measure of a thing; how much of it there is.'],
  ]);
  const gram = block(root, 'gram', [['ar', 'كل غرام محسوب.'], ['en serif', 'Every gram, counted.']]);

  // ---------------- reveal
  const reveal = block(root, 'top-head', [['ar', 'ميزان يرى ما تأكل'], ['en serif', 'The kitchen scale that sees what you eat.']]);
  const facts = h('div', 'facts', '', root);
  const factEls = [
    ['يزن بالغرام', 'Weighs to the gram'],
    ['يصوّر من الأعلى', 'Photographs from above'],
    ['يحلّل بـ Gemini', 'Understood by Gemini'],
  ].map(([ar, en]) => h('div', 'fact', `<span class="ar">${ar}</span><span class="en">${en}</span>`, facts));

  // ---------------- inside
  const insideHead = block(root, 'top-head', [['ar', 'ما بداخله'], ['en serif', 'What’s inside.']]);
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('class', 'leaders');
  svg.setAttribute('viewBox', '0 0 1080 1920');
  root.appendChild(svg);
  const CALL = [
    { key: 'cam', side: 'r', y: 300, en: 'Camera Module 3', ar: 'كاميرا ترى الطبق من الأعلى' },
    { key: 'cell', side: 'l', y: 700, en: 'Load cell', ar: 'خلية الوزن تحت الطبق' },
    { key: 'hx', side: 'r', y: 1000, en: 'HX711, 24-bit', ar: 'تحوّل الوزن إلى رقم' },
    { key: 'pi', side: 'l', y: 1300, en: 'Raspberry Pi 4', ar: 'يدير الميزان ويتصل بهاتفك' },
    { key: 'screen', side: 'r', y: 1560, en: '3.5-inch touchscreen', ar: 'شاشة لمس على الميزان' },
  ].map((c) => {
    const label = h('div', `callout ${c.side}`, `<span class="en">${c.en}</span><span class="ar">${c.ar}</span>`, root);
    const line = document.createElementNS('http://www.w3.org/2000/svg', 'polyline');
    line.setAttribute('pathLength', '1');
    const dot = document.createElementNS('http://www.w3.org/2000/svg', 'circle');
    dot.setAttribute('r', '7');
    svg.append(line, dot);
    return { ...c, label, line, dot };
  });

  // ---------------- weigh
  const weighHead = block(root, 'chapter-head long', [['num', '01'], ['ar', 'ضعه على الميزان'], ['en serif', 'Put it on the scale.']], 0.1);
  const weight = h('div', 'weight', '', root);
  const weightNum = locked(weight, 'num');
  h('span', 'unit', 'g', weight);
  const status = h('div', 'status', '<i></i><span class="ar">ثابت</span><span class="en">Stable</span>', root);
  const shot = block(root, 'note', [['ar', 'يصوره من الأعلى لحظة ثباته'], ['en', 'Photographed from above the moment it settles.']]);

  // ---------------- see
  const finder = h('div', 'finder', '<i></i><i></i><i></i><i></i><b class="cross"></b>', root);
  const finderLabel = h('div', 'finder-label', '<span class="ar">ما تراه كاميرا الميزان</span><span class="en">What the scale’s camera sees</span>', root);
  const box = h('div', 'detect', '<i></i><i></i><i></i><i></i><s></s>', root);
  const scanLine = box.querySelector('s');
  const tag = h('div', 'tag', `<span class="ar">${READING.foodAr}</span><span class="en">${READING.food}</span>`, root);
  const seeHead = block(root, 'chapter-head low', [['num', '02'], ['ar', 'صوّره'], ['en serif', 'See it.']], 0.1);

  // ---------------- know
  const knowHead = block(root, 'chapter-head', [['num', '03'], ['ar', 'اعرف سعراته'], ['en serif', 'Know its calories.']], 0.1);
  const edible = block(root, 'note edible', [
    ['ar', `${READING.grams} غ على الميزان، ويُحسب ما يؤكل منها فقط`],
    ['en', `${READING.grams} g on the scale. Only the part you eat is counted.`],
  ]);
  const kcal = h('div', 'kcal', 'kcal', root);
  const resultLine = block(root, 'result-line', [
    ['en', `<b>${READING.food}</b>&ensp;·&ensp;${READING.grams} g&ensp;·&ensp;<em>Gemini estimate</em>`],
  ]);
  const NUT = [
    ['Carbs', 'كربوهيدرات', READING.carbs, 'carbs'],
    ['Sugar', 'سكر', READING.sugar, 'sugar'],
    ['Protein', 'بروتين', READING.protein, 'protein'],
    ['Fat', 'دهون', READING.fat, 'fat'],
  ];
  const barLabels = NUT.map(([en, ar, v, c]) => h('div', `bar-label ${c}`, `<b>${v.toFixed(1)} g</b><span class="en">${en}</span><span class="ar">${ar}</span>`, root));
  const speed = block(root, 'note speed', [['ar', 'من الصورة إلى النتيجة في نحو 3 ثوانٍ'], ['en', 'About 3 seconds from photo to result.']]);

  // ---------------- life: Gulf kitchens, then three features
  const dishesHead = block(root, 'top-head', [['ar', 'صنع لمطبخنا'], ['en serif', 'Made for Gulf kitchens.']]);
  const marquee = h('div', 'marquee', '', root);
  const ROWS = [
    ['ar fill', 'كبسة · جريش · سليق · مرقوق · هريس · قرصان · '],
    ['en', 'Kabsa · Jareesh · Saleeg · Margoog · Harees · Qursan · '],
    ['ar line', 'مطازيز · مندي · تمر · لبن · سمبوسة · لقيمات · '],
    ['en', 'Matazeez · Mandi · Dates · Laban · Sambosa · Luqaimat · '],
    ['ar fill', 'مضغوط · حنيذ · عصيدة · بلاليط · مقلوبة · شوربة · '],
  ].map(([c, str]) => {
    const row = h('div', `mrow ${c}`, '', marquee);
    row.innerHTML = `<span>${str.repeat(4)}</span>`;
    return row;
  });

  const beatA = block(root, 'top-head', [['ar', 'وضع السكري'], ['en serif', 'Diabetes mode: carbs first, and a warning before you eat.']]);
  const carb = h('div', 'carb', '', root);
  h('div', 'carb-label', '<span class="ar">الكربوهيدرات في هذه الوجبة</span><span class="en">Carbs in this meal</span>', carb);
  const track = h('div', 'carb-track', '', carb);
  const fillOk = h('div', 'carb-fill ok', '', track);
  const fillOver = h('div', 'carb-fill over', '', track);
  const limit = h('div', 'carb-limit', '<i></i><span>45 g</span>', track);
  const warn = h('div', 'warn', '<p class="ar">قبل أن تأكل: هذه الوجبة تتجاوز حدّك</p><p class="en">Before you eat: this meal passes your limit.</p>', root);

  const beatB = block(root, 'top-head', [['ar', 'وضع رمضان'], ['en serif', 'Ramadan mode knows Iftar from Suhoor.']]);
  const moon = h('div', 'moon', '<svg viewBox="0 0 400 400"><path d="M262 64 A150 150 0 1 0 262 336 A118 118 0 1 1 262 64 Z" pathLength="1"/></svg>', root);
  const moonPath = moon.querySelector('path');
  const meals = h('div', 'meals', '<span><b class="ar">إفطار</b><b class="en">Iftar</b></span><span><b class="ar">سحور</b><b class="en">Suhoor</b></span>', root);
  const mealPills = [...meals.children];

  const beatC = block(root, 'top-head', [['ar', 'تقرير لطبيبك'], ['en serif', 'A report your doctor can read, made from your meals.']]);
  const report = h('div', 'report', '', root);
  const page = h('div', 'page', '', report);
  const pageHead = h('div', 'page-head', '', page);
  wordmark(pageHead, 'page-wm');
  h('div', 'page-title', '<span class="ar">تقرير الطبيب</span><span class="en">Doctor’s report</span>', pageHead);
  const bars = h('div', 'page-bars', '', page);
  const barH = [52, 64, 47, 71, 58, 44, 66, 61, 49, 55, 69, 46, 57, 63];
  const barEls = barH.map(() => h('i', '', '', bars));
  const lineEls = [...h('div', 'page-lines', '<i></i><i></i><i></i><i></i><i></i>', page).children];

  // ---------------- outro
  const cta = block(root, 'cta', [['ar big', 'جرّبه الآن'], ['ar', 'ضع أي طعام على الميزان'], ['en', 'Try it now. Put any food on the scale.']], 0.16);
  const arrow = h('div', 'arrow', '<i></i>', root);

  // ---------------------------------------------------------------- per frame
  return function update(t, s) {
    // grain: a new offset 24 times a second
    const gf = Math.floor(t * 24);
    grain.style.backgroundPosition = `${(gf * 73) % 256}px ${(gf * 151) % 256}px`;
    // chrome: the scrim sits under text that would otherwise land on the white scale
    fadeEl(scrim, Math.max(env(t, 42.2, 43, 53.6, 54), env(t, 61.2, 62, 75.4, 76), env(t, 89.6, 91, 98.4, 100), env(t, 23, 23.6, 28.2, 28.8)), null);
    const brandOn = env(t, 8.4, 9.4, 88.4, 89.2) * (t >= K.povCut && t < 61 ? 0 : 1);
    fadeEl(brand, brandOn, null);
    const railOn = env(t, K.chapter[0], K.chapter[0] + 0.6, K.chapter[1], K.chapter[1] + 0.5);
    fadeEl(rail, railOn, null);
    const spans = [[42, 54], [54, 61], [61, 76]];
    chapters.forEach(({ c, bar }, i) => {
      const [a, b] = spans[i];
      c.classList.toggle('on', t >= a && t < b);
      bar.style.transform = `scaleX(${seg(t, a, b).toFixed(3)})`;
    });

    // logo act
    const introOut = prog(t, ...K.logoOut);
    vis(intro, t < K.logoOut[1]);
    intro.style.opacity = (1 - introOut).toFixed(3);
    wm.letters.forEach((p, i) => {
      const k = prog(t, 3.2 + i * 0.12, 3.9 + i * 0.12, ease.outQuart);
      p.style.opacity = k.toFixed(3);
      p.style.transform = `translateY(${((1 - k) * 60).toFixed(1)}px)`;
    });
    introAr(t, 4.3, 99);
    introTag(t, 5.2, 99);

    // the word
    word(t, K.wordIn, K.wordOut);
    pron(t, K.wordIn + 0.5, K.wordOut);
    def(t, K.defIn, K.wordOut);
    gram(t, K.gramIn, K.wordOut);

    // reveal
    reveal(t, K.revealHead[0], K.revealHead[1]);
    vis(facts, t > 23 && t < 29);
    factEls.forEach((f, i) => {
      const k = prog(t, 23.4 + i * 0.25, 24.3 + i * 0.25, ease.outQuart);
      const out = prog(t, 27.9, 28.5);
      fadeEl(f, k * (1 - out), `translateY(${((1 - k) * 30).toFixed(1)}px)`);
    });

    // inside
    insideHead(t, K.callouts[0] - 1.6, K.collapse[0] - 0.4);
    const cOn = t > K.callouts[0] && t < K.collapse[0] + 0.6 && s.callouts;
    vis(svg, cOn);
    CALL.forEach((c, i) => {
      const tin = K.callouts[0] + i * 0.4;
      const k = prog(t, tin, tin + 0.8, ease.outQuart);
      const out = prog(t, K.collapse[0] - 0.4, K.collapse[0] + 0.2);
      fadeEl(c.label, k * (1 - out), `translateY(${((1 - k) * 20).toFixed(1)}px)`);
      c.label.style.top = `${c.y}px`;
      if (!cOn) return;
      const p = s.callouts[c.key];
      const x0 = c.side === 'l' ? 330 : 750;
      const elbow = c.side === 'l' ? x0 + 40 : x0 - 40;
      c.line.setAttribute('points', `${x0},${c.y + 48} ${elbow},${c.y + 48} ${p.x.toFixed(1)},${p.y.toFixed(1)}`);
      c.line.style.strokeDashoffset = (1 - prog(t, tin + 0.2, tin + 1.0, ease.inOut)).toFixed(3);
      c.line.style.opacity = (1 - out).toFixed(3);
      c.dot.setAttribute('cx', p.x.toFixed(1));
      c.dot.setAttribute('cy', p.y.toFixed(1));
      c.dot.style.opacity = (prog(t, tin + 0.9, tin + 1.2) * (1 - out)).toFixed(3);
    });

    // weigh
    weighHead(t, K.weighHead[0], K.weighHead[1]);
    // The weight hands over to the note when the photo is taken.
    const wOn = env(t, K.drop[1] - 0.5, K.drop[1], K.flash - 0.1, K.flash + 0.4);
    fadeEl(weight, wOn, null);
    weightNum(reading(t, K.drop[1], READING.grams));
    status.classList.toggle('on', t > K.drop[1] + 1.6);
    fadeEl(status, wOn, null);
    shot(t, K.flash + 0.3, K.weighHead[1] - 0.2);

    // see
    const fOn = env(t, K.povCut, K.povCut + 0.3, 60.4, 61);
    fadeEl(finder, fOn, null);
    fadeEl(finderLabel, fOn * prog(t, K.povCut + 0.2, K.povCut + 0.8), null);
    const b = s.fruitBox;
    if (b) {
      const pad = lerp(90, 26, prog(t, K.scan[0], K.scan[0] + 0.7, ease.outQuart));
      Object.assign(box.style, {
        left: `${b.x0 - pad}px`, top: `${b.y0 - pad}px`, width: `${b.x1 - b.x0 + pad * 2}px`, height: `${b.y1 - b.y0 + pad * 2}px`,
      });
      tag.style.left = `${(b.x0 + b.x1) / 2}px`;
      tag.style.top = `${b.y0 - pad - 96}px`;
    }
    fadeEl(box, env(t, K.scan[0], K.scan[0] + 0.4, 60.2, 60.8), null);
    scanLine.style.top = `${(seg(t, ...K.scan) * 100).toFixed(2)}%`;
    scanLine.style.opacity = env(t, K.scan[0], K.scan[0] + 0.2, K.scan[1] - 0.2, K.scan[1]).toFixed(3);
    const tk = prog(t, K.label, K.label + 0.7, ease.outQuart);
    fadeEl(tag, tk * (1 - prog(t, 60.2, 60.8)), `translate(-50%, ${((1 - tk) * 16).toFixed(1)}px)`);
    seeHead(t, K.seeHead[0], K.seeHead[1]);

    // know
    knowHead(t, K.knowHead[0], K.knowHead[1]);
    edible(t, K.edibleNote[0], K.edibleNote[1]);
    const k88 = env(t, K.fly88[1] - 0.2, K.fly88[1] + 0.6, K.flyBars[0] - 0.3, K.flyBars[0] + 0.2);
    fadeEl(kcal, k88, `translateX(${((1 - k88) * -20).toFixed(1)}px)`);
    resultLine(t, K.fly88[1] + 0.3, K.flyBars[0] - 0.5);
    barLabels.forEach((l, i) => {
      const k = prog(t, K.flyBars[1] - 0.3 + i * 0.12, K.flyBars[1] + 0.5 + i * 0.12, ease.outQuart);
      const out = prog(t, K.knowOut[0] - 0.2, K.knowOut[0] + 0.4);
      fadeEl(l, k * (1 - out), `translate(-50%, ${((1 - k) * 18).toFixed(1)}px)`);
      if (s.bars) {
        l.style.left = `${s.bars.cols[i]}px`;
        l.style.top = `${s.bars.base + 26}px`;
      }
    });
    speed(t, K.speed[0], K.speed[1]);

    // life
    dishesHead(t, K.dishes[0] + 0.1, K.dishes[1] - 0.5);
    fadeEl(marquee, env(t, K.dishes[0], K.dishes[0] + 0.6, K.dishes[1] - 0.5, K.dishes[1] + 0.1), null);
    ROWS.forEach((row, i) => {
      const dir = i % 2 ? 1 : -1;
      const x = dir * ((t - K.dishes[0]) * (60 + i * 14)) - (dir > 0 ? 1600 : 200);
      row.firstChild.style.transform = `translateX(${x.toFixed(1)}px)`;
    });

    const [A, B, C] = K.beats;
    beatA(t, A[0] + 0.1, A[1] - 0.45);
    const aOn = env(t, A[0] + 0.3, A[0] + 0.8, A[1] - 0.4, A[1]);
    fadeEl(carb, aOn, null);
    const LIMIT = 45 / 70;
    const val = (62 / 70) * prog(t, A[0] + 0.7, A[0] + 2.0, ease.inOut);
    fillOk.style.width = `${Math.min(val, LIMIT) * 100}%`;
    fillOver.style.left = `${LIMIT * 100}%`;
    fillOver.style.width = `${Math.max(0, val - LIMIT) * 100}%`;
    limit.style.left = `${LIMIT * 100}%`;
    const wk = prog(t, A[0] + 1.8, A[0] + 2.4, ease.outQuart);
    fadeEl(warn, wk * aOn, `translateY(${((1 - wk) * 20).toFixed(1)}px)`);

    beatB(t, B[0] + 0.1, B[1] - 0.45);
    const bOn = env(t, B[0] + 0.2, B[0] + 0.6, B[1] - 0.4, B[1]);
    fadeEl(moon, bOn, null);
    moonPath.style.strokeDashoffset = (1 - prog(t, B[0] + 0.3, B[0] + 1.6, ease.inOut)).toFixed(3);
    moonPath.style.fillOpacity = prog(t, B[0] + 1.3, B[0] + 2.0).toFixed(3);
    mealPills.forEach((p, i) => {
      const k = prog(t, B[0] + 1.5 + i * 0.25, B[0] + 2.1 + i * 0.25, ease.outQuart);
      fadeEl(p, k * bOn, `translateY(${((1 - k) * 18).toFixed(1)}px)`);
    });

    beatC(t, C[0] + 0.1, C[1] - 0.45);
    const cOn2 = env(t, C[0] + 0.2, C[0] + 0.7, C[1] - 0.4, C[1]);
    const tilt = prog(t, C[0] + 0.2, C[0] + 2.0, ease.outQuart);
    fadeEl(report, cOn2, null);
    page.style.transform = `rotateX(${lerp(40, 9, tilt)}deg) rotateZ(${lerp(-7, -2, tilt)}deg) translateY(${lerp(140, 0, tilt)}px)`;
    barEls.forEach((el, i) => {
      el.style.height = `${barH[i] * prog(t, C[0] + 0.8 + i * 0.05, C[0] + 1.4 + i * 0.05, ease.outQuart)}%`;
    });
    lineEls.forEach((l, i) => {
      l.style.transform = `scaleX(${prog(t, C[0] + 1.4 + i * 0.1, C[0] + 2.0 + i * 0.1, ease.outQuart)})`;
    });

    // outro
    cta(t, K.cta[0], K.fade[0]);
    fadeEl(arrow, env(t, K.cta[0] + 1.2, K.cta[0] + 1.8, K.fade[0], K.fade[0] + 0.6), null);
    const cyc = ((t - K.cta[0]) % 1.6) / 1.6;
    arrow.firstChild.style.transform = `translateY(${(cyc * 60).toFixed(1)}px)`;
    arrow.firstChild.style.opacity = (1 - cyc).toFixed(3);
  };
}
