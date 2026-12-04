// The text half of the display: headlines, the weight, results and the daily-life scenes, as HTML over the 3D.
// Arabic wipes in from the right and English from the left, each in its own reading direction.
import { LOGO } from './logo_paths.js';
import { RING } from './photos.js';
import { K, SALEEG, PLATE, clamp, lerp, seg, prog, env, ease, reading } from './anim.js';

const h = (tag, cls, html = '', parent) => {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (html) e.innerHTML = html;
  if (parent) parent.appendChild(e);
  return e;
};

/** A number whose digits each keep the same width, so a changing weight does not jitter. */
function lockedNumber(parent, cls) {
  const e = h('span', `locked ${cls ?? ''}`, '', parent);
  let last = null;
  return (n) => {
    const s = String(n);
    if (s === last) return;
    last = s;
    e.innerHTML = [...s].map((c) => `<span class="d">${c}</span>`).join('');
  };
}

/** Soft-edged wipe: p=0 hidden, p=1 shown, from the right (Arabic) or the left (English). */
function wipe(e, p, fromRight) {
  if (p >= 1) {
    e.style.webkitMaskImage = e.style.maskImage = 'none';
    return;
  }
  const edge = lerp(-25, 100, p);
  const dir = fromRight ? 'to left' : 'to right';
  const m = `linear-gradient(${dir}, #000 ${edge}%, transparent ${edge + 25}%)`;
  e.style.webkitMaskImage = e.style.maskImage = m;
}

function show(e, o, extra = '') {
  e.style.opacity = o.toFixed(3);
  e.style.visibility = o > 0.001 ? 'visible' : 'hidden';
  if (extra !== null) e.style.transform = extra;
}

/** A headline in both languages. Arabic first, English a beat later. */
function headline(parent, ar, en, cls = '') {
  const root = h('div', `headline ${cls}`, '', parent);
  const a = h('p', 'ar', ar, root);
  const e = h('p', 'en', en, root);
  return (t, [tin, tout]) => {
    const on = t > tin && t < tout + 0.6;
    root.style.visibility = on ? 'visible' : 'hidden';
    if (!on) return;
    const pa = prog(t, tin, tin + 1.1, ease.out);
    const pe = prog(t, tin + 0.35, tin + 1.45, ease.out);
    const out = prog(t, tout, tout + 0.6, ease.inOut);
    wipe(a, pa, true);
    wipe(e, pe, false);
    root.style.opacity = (1 - out).toFixed(3);
    root.style.transform = `translateY(${(-24 * out).toFixed(1)}px)`;
    root.style.filter = out > 0 ? `blur(${(out * 8).toFixed(1)}px)` : 'none';
  };
}

function wordmarkSvg(parent, cls) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('viewBox', `0 0 ${LOGO.wordmarkWidth} ${LOGO.wordmarkHeight}`);
  svg.setAttribute('class', cls);
  svg.setAttribute('aria-label', 'Miqdar');
  const letters = LOGO.wordmarkLetters.map((d) => {
    const p = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    p.setAttribute('d', d);
    svg.appendChild(p);
    return p;
  });
  parent.appendChild(svg);
  return { svg, letters };
}

export function createOverlay(root) {
  // ---------------- intro
  const intro = h('div', 'intro', '', root);
  const wm = wordmarkSvg(intro, 'wordmark');
  const introAr = h('p', 'intro-ar', 'مقدار', intro);
  const introTag = headline(intro, 'اعرف ما في طبقك بالغرام', 'Know what’s on your plate, to the gram.', 'intro-tag');

  // ---------------- problem
  const h1 = headline(root, 'تطبيقات السعرات تخمّن الكمية', 'Calorie apps guess the portion.');
  const h2 = headline(root, 'مقدار يزنها.', 'Miqdar weighs it.', 'big');
  const guessSpots = [
    { x: 196, y: 760, g: '180' }, { x: 880, y: 830, g: '350' }, { x: 160, y: 1250, g: '260' },
    { x: 900, y: 1230, g: '420' }, { x: 540, y: 1420, g: '300' },
  ];
  const guesses = guessSpots.map((s) => {
    const e = h('div', 'guess', `${s.g} g<span>?</span>`, root);
    e.dataset.x = s.x;
    e.dataset.y = s.y;
    return e;
  });

  // ---------------- weigh
  const h3 = headline(root, 'ضع طعامك على الميزان', 'Put your food on the scale.');
  const weight = h('div', 'weight', '', root);
  const weightNum = lockedNumber(weight, 'num');
  h('span', 'unit', 'g', weight);
  const status = h('div', 'status', '<i></i><span class="ar">ثابت</span><span class="en">Stable</span>', root);
  const capCaption = h('div', 'caption', '<p class="ar">ثم تلتقط الكاميرا صورته من الأعلى</p><p class="en">Then the camera photographs it from above.</p>', root);
  const brackets = h('div', 'brackets', '<i></i><i></i><i></i><i></i>', root);
  const flash = h('div', 'flash', '', root);

  // ---------------- understand
  const h4 = headline(root, 'يتعرّف على الطبق ويحسب سعراته', 'It recognises the dish and works out its calories.');
  const dishName = h('div', 'dish-name', '<p class="ar">سليق</p><p class="en">Saleeg</p>', root);
  const formula = h(
    'div', 'formula',
    '<p class="ar">السعرات لكل 100 غ × الجزء المأكول × الوزن</p><p class="en">Calories per 100 g × edible part × weight</p>',
    root,
  );
  const result = h('div', 'result', '', root);
  const resGrams = h('div', 'res-grams', `${SALEEG.grams} g`, result);
  h('div', 'res-arrow', '', result);
  const resKcal = h('div', 'res-kcal', '', result);
  const kcalNum = lockedNumber(resKcal, 'num');
  h('span', 'unit', 'kcal', resKcal);
  const estimate = h('div', 'estimate', '<span class="ar">تقدير Gemini</span><span class="en">Gemini estimate</span>', root);
  const speed = h('div', 'speed', '<p class="ar">في نحو 3 ثوانٍ من الصورة إلى النتيجة</p><p class="en">About 3 seconds from photo to result.</p>', root);

  // ---------------- mixed plate
  const h5 = headline(root, 'أضف الأصناف واحدًا تلو الآخر', 'Add foods one at a time.');
  const chip1 = h('div', 'chip', `<span class="ar">الصنف 1</span><span class="en">Food 1</span><b>${PLATE.first} g</b>`, root);
  const chip2 = h('div', 'chip', `<span class="ar">الصنف 2</span><span class="en">Food 2</span><b>${PLATE.second} g</b>`, root);
  const delta = h('div', 'delta', `+${PLATE.second} g`, root);
  const keepStill = h('div', 'keep-still', '<span class="ar">ثبّت الطبق، يُسجَّل الصنف</span><span class="en">Keep still, recording the food</span>', root);

  // ---------------- gulf ring
  const h6 = headline(root, 'صُنع للأكل السعودي والخليجي', 'Made for Saudi and Gulf food.');
  const ringNames = RING.map((r) => h('div', 'ring-name', `<p class="ar">${r.ar}</p><p class="en">${r.en}</p>`, root));

  // ---------------- daily life
  const hA = headline(root, 'وضع السكري ينبّهك قبل أن تأكل', 'Diabetes mode warns you before you eat.');
  const carb = h('div', 'carb', '', root);
  h('div', 'carb-label', '<span class="ar">الكربوهيدرات في هذه الوجبة</span><span class="en">Carbs in this meal</span>', carb);
  const track = h('div', 'carb-track', '', carb);
  const fillOk = h('div', 'carb-fill ok', '', track);
  const fillOver = h('div', 'carb-fill over', '', track);
  const limit = h('div', 'carb-limit', '<i></i><span>45 g</span>', track);
  const warn = h('div', 'warn', '<p class="ar">قبل أن تأكل: هذه الوجبة تتجاوز حدّك</p><p class="en">Before you eat: this meal passes your limit.</p>', root);

  const hB = headline(root, 'وضع رمضان، بالإفطار والسحور', 'Ramadan mode, with Iftar and Suhoor.');
  const moon = h('div', 'moon', `<svg viewBox="0 0 400 400"><path d="M262 64 A150 150 0 1 0 262 336 A118 118 0 1 1 262 64 Z" pathLength="1"/></svg>`, root);
  const moonPath = moon.querySelector('path');
  const meals = h('div', 'meals', '<span><b class="ar">إفطار</b><b class="en">Iftar</b></span><span><b class="ar">سحور</b><b class="en">Suhoor</b></span>', root);
  const mealPills = [...meals.children];

  const hC = headline(root, 'تقرير لطبيبك من وجباتك', 'A report for your doctor, made from your meals.');
  const report = h('div', 'report', '', root);
  const page = h('div', 'page', '', report);
  const pageHead = h('div', 'page-head', '', page);
  const miniMark = wordmarkSvg(pageHead, 'page-wordmark');
  miniMark.svg.setAttribute('aria-hidden', 'true');
  h('div', 'page-title', '<span class="ar">تقرير الطبيب</span><span class="en">Doctor’s report</span>', pageHead);
  const bars = h('div', 'page-bars', '', page);
  const barH = [52, 64, 47, 71, 58, 44, 66, 61, 49, 55, 69, 46, 57, 63];
  const barEls = barH.map(() => h('i', '', '', bars));
  const lines = h('div', 'page-lines', '<i></i><i></i><i></i><i></i><i></i>', page);
  const lineEls = [...lines.children];

  // ---------------- outro
  const cta = h('div', 'cta', '<p class="ar big">جرّبه الآن</p><p class="ar">ضع أي طعام على الميزان أمامك</p><p class="en">Try it now. Put any food on the scale in front of you.</p>', root);
  const outroWm = wordmarkSvg(root, 'wordmark outro-wm').svg;
  const credits = h(
    'div', 'credits',
    'Food photos from Wikimedia Commons, CC0 and public domain. Saleeg by Basil343, CC BY-SA 4.0.',
    root,
  );

  // ---------------------------------------------------------------- per frame
  return function update(t, screen) {
    // Intro: wordmark letter by letter, then the Arabic name and the line.
    const introOut = prog(t, ...K.introOut, ease.inOut);
    intro.style.visibility = t < K.introOut[1] ? 'visible' : 'hidden';
    intro.style.opacity = (1 - introOut).toFixed(3);
    wm.letters.forEach((p, i) => {
      const k = prog(t, 3.3 + i * 0.13, 3.9 + i * 0.13, ease.out);
      p.style.opacity = k.toFixed(3);
      p.style.transform = `translateY(${(1 - k) * 40}px)`;
    });
    const arK = prog(t, 4.4, 5.4, ease.out);
    wipe(introAr, arK, true);
    introTag(t, [5.5, K.introOut[0]]);

    // Problem
    h1(t, K.h1);
    h2(t, K.h2);
    guesses.forEach((g, i) => {
      const tin = K.guesses[0] + i * 0.5;
      const out = prog(t, K.guesses[1], K.guesses[1] + 0.7, ease.in);
      const vis = prog(t, tin, tin + 0.6, ease.out) * (1 - out);
      // A guess never settles: it flickers.
      const flick = 0.72 + 0.28 * Math.sin(t * (5 + i) + i * 2);
      const x = +g.dataset.x;
      const y = +g.dataset.y;
      const drift = Math.sin(t * 0.7 + i) * 8;
      const away = out * 90;
      const dx = (x - 540) / 540;
      const dy = (y - 1010) / 500;
      show(g, vis * flick, `translate(-50%, -50%) translate(${dx * away}px, ${dy * away + drift}px)`);
      g.style.left = `${x}px`;
      g.style.top = `${y}px`;
      g.style.filter = `blur(${((1 - vis) * 6 + (i % 2) * 0.6).toFixed(1)}px)`;
    });

    // Weigh
    h3(t, K.h3);
    const wOn = env(t, K.land - 0.6, K.land - 0.1, K.weighOut[0], K.weighOut[0] + 0.6)
      + env(t, K.food1Land - 0.6, K.food1Land - 0.1, K.plateOut[0], K.plateOut[0] + 0.6);
    show(weight, clamp(wOn), null);
    if (t < 35) weightNum(reading(t, K.land, SALEEG.grams));
    else weightNum(t < K.food2Land ? reading(t, K.food1Land, PLATE.first) : reading(t, K.food2Land, PLATE.first + PLATE.second, PLATE.first));
    const stableAt = t < 35 ? K.land + 1.6 : (t < K.food2Land ? K.food1Land + 1.6 : K.food2Land + 1.6);
    const stable = t > stableAt;
    status.classList.toggle('on', stable);
    show(status, clamp(wOn) * (t > K.land - 0.1 ? 1 : 0), null);

    // Capture: a flash, and corners closing on the plate.
    const fl = t > K.flash && t < K.flash + 0.5 ? Math.exp(-(t - K.flash) * 9) : 0;
    show(flash, fl * 0.55, null);
    const br = env(t, K.flash - 0.25, K.flash, K.capCaption[1] - 1.0, K.capCaption[1] - 0.4);
    if (br > 0 && screen.dish) {
      const d = screen.dish;
      const pad = lerp(60, 18, prog(t, K.flash - 0.25, K.flash + 0.2, ease.out));
      Object.assign(brackets.style, {
        left: `${d.x - d.rx - pad}px`, top: `${d.y - d.ry - pad}px`,
        width: `${(d.rx + pad) * 2}px`, height: `${(d.ry + pad) * 2}px`,
      });
    }
    show(brackets, br, null);
    const cc = env(t, K.capCaption[0], K.capCaption[0] + 0.7, K.capCaption[1] - 0.5, K.capCaption[1]);
    show(capCaption, cc, `translateY(${(1 - prog(t, K.capCaption[0], K.capCaption[0] + 0.7, ease.out)) * 16}px)`);

    // Understand
    h4(t, K.h4);
    const uOut = 1 - prog(t, ...K.understandOut, ease.inOut);
    const nm = prog(t, K.name, K.name + 0.8, ease.out);
    show(dishName, nm * uOut, null);
    wipe(dishName.children[0], nm, true);
    wipe(dishName.children[1], prog(t, K.name + 0.25, K.name + 1.05, ease.out), false);
    show(formula, prog(t, K.formula, K.formula + 0.8, ease.out) * uOut, `translateY(${(1 - prog(t, K.formula, K.formula + 0.8, ease.out)) * 14}px)`);
    const rs = prog(t, K.result, K.result + 0.6, ease.out);
    show(result, rs * uOut, null);
    kcalNum(Math.round(SALEEG.kcal * ease.outQuart(seg(t, K.result + 0.2, K.result + 1.4))));
    resGrams.style.opacity = rs;
    show(estimate, prog(t, K.result + 1.2, K.result + 1.8) * uOut, null);
    show(speed, prog(t, K.speed, K.speed + 0.8, ease.out) * uOut, `translateY(${(1 - prog(t, K.speed, K.speed + 0.8, ease.out)) * 14}px)`);

    // Mixed plate
    h5(t, K.h5);
    const pOut = 1 - prog(t, K.plateOut[0], K.plateOut[0] + 0.5);
    const place = (e, at, dy) => {
      if (!at) return;
      e.style.left = `${at.x}px`;
      e.style.top = `${at.y + dy}px`;
    };
    place(chip1, screen.food1, -170);
    place(chip2, screen.food2, 140);
    show(chip1, prog(t, K.arc1[1], K.arc1[1] + 0.5, ease.out) * pOut, null);
    show(chip2, prog(t, K.arc2[1], K.arc2[1] + 0.5, ease.out) * pOut, null);
    show(delta, env(t, K.food2Land + 0.1, K.food2Land + 0.5, K.arc2[1], K.arc2[1] + 0.6), `translate(-50%, ${(-20 * prog(t, K.food2Land, K.arc2[1])).toFixed(1)}px)`);
    const ks = Math.max(env(t, K.arc1[0] - 0.2, K.arc1[0], K.arc1[1], K.arc1[1] + 0.3), env(t, K.arc2[0] - 0.2, K.arc2[0], K.arc2[1], K.arc2[1] + 0.3));
    show(keepStill, ks, null);

    // Gulf ring: the name of the dish at the front.
    h6(t, K.h6);
    const ringVis = env(t, K.ringIn[0] + 1.0, K.ringIn[1] + 0.2, K.ringOut[0] - 0.4, K.ringOut[0] + 0.2);
    ringNames.forEach((e, i) => {
      const a = screen.ring?.[i] ?? Math.PI;
      // The nearest dish's name stays up; it hands over to the next one as they pass half-way.
      const half = Math.PI / RING.length;
      const near = clamp((half - Math.abs(a)) / (half * 0.35));
      show(e, near * ringVis, `translate(-50%, 0) translateX(${(-a * 220).toFixed(1)}px)`);
    });

    // Daily life A: diabetes
    hA(t, K.beatA);
    const aOn = env(t, K.beatA[0] + 0.3, K.beatA[0] + 0.9, K.beatA[1] - 0.2, K.beatA[1] + 0.4);
    show(carb, aOn, null);
    const fillK = prog(t, K.beatA[0] + 0.9, K.beatA[0] + 2.4, ease.inOut);
    const LIMIT = 45 / 70;
    const val = (62 / 70) * fillK;
    fillOk.style.width = `${Math.min(val, LIMIT) * 100}%`;
    fillOver.style.left = `${LIMIT * 100}%`;
    fillOver.style.width = `${Math.max(0, val - LIMIT) * 100}%`;
    limit.style.left = `${LIMIT * 100}%`;
    const over = val > LIMIT;
    carb.classList.toggle('over', over);
    const wk = prog(t, K.beatA[0] + 2.2, K.beatA[0] + 2.8, ease.out);
    show(warn, wk * aOn, `translateY(${(1 - wk) * 18}px)`);

    // B: Ramadan
    hB(t, K.beatB);
    const bOn = env(t, K.beatB[0] + 0.2, K.beatB[0] + 0.6, K.beatB[1] - 0.2, K.beatB[1] + 0.4);
    show(moon, bOn, null);
    moonPath.style.strokeDashoffset = (1 - prog(t, K.beatB[0] + 0.3, K.beatB[0] + 2.0, ease.inOut)).toFixed(3);
    moonPath.style.fillOpacity = prog(t, K.beatB[0] + 1.6, K.beatB[0] + 2.4).toFixed(3);
    mealPills.forEach((p, i) => {
      const k = prog(t, K.beatB[0] + 1.8 + i * 0.3, K.beatB[0] + 2.4 + i * 0.3, ease.out);
      show(p, k * bOn, `translateY(${(1 - k) * 16}px)`);
    });

    // C: the doctor's report
    hC(t, K.beatC);
    const cOn = env(t, K.beatC[0] + 0.2, K.beatC[0] + 0.7, K.beatC[1] - 0.2, K.beatC[1] + 0.3);
    const tilt = prog(t, K.beatC[0] + 0.2, K.beatC[0] + 2.2, ease.out);
    show(report, cOn, null);
    page.style.transform = `rotateX(${lerp(38, 10, tilt)}deg) rotateZ(${lerp(-6, -2, tilt)}deg) translateY(${lerp(120, 0, tilt)}px)`;
    barEls.forEach((b, i) => {
      const k = prog(t, K.beatC[0] + 0.9 + i * 0.06, K.beatC[0] + 1.5 + i * 0.06, ease.out);
      b.style.height = `${barH[i] * k}%`;
    });
    lineEls.forEach((l, i) => {
      l.style.transform = `scaleX(${prog(t, K.beatC[0] + 1.6 + i * 0.1, K.beatC[0] + 2.2 + i * 0.1, ease.out)})`;
    });

    // Outro
    const ctaOn = env(t, K.cta[0], K.cta[0] + 0.8, K.fade[0], K.fade[1] - 0.3);
    show(cta, ctaOn, null);
    [...cta.children].forEach((p, i) => {
      const k = prog(t, K.cta[0] + i * 0.35, K.cta[0] + 1.1 + i * 0.35, ease.out);
      wipe(p, k, p.classList.contains('ar'));
    });
    const owm = env(t, K.outroIn[0] + 0.8, K.outroIn[1] + 0.2, K.fade[0], K.fade[1] - 0.3);
    show(outroWm, owm, null);
    show(credits, env(t, K.credits[0], K.credits[0] + 1, K.credits[1], K.credits[1] + 0.6) * 0.9, null);
  };
}
