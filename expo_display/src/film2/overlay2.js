// Film 2's type: black on white. The question, the two readings, the columns, the plate's additions, the link,
// the day's clock and reminders, the end. Lines rise out of masks, as in film 1.
import { h, vis, fadeEl, wordmark, block, locked } from '../overlay.js';
import { seg, prog, env, ease, reading, lerp } from '../anim.js';
import { K2, BANANA, BISCUIT, PER100, PLATE, tAtHour } from './anim2.js';

const BELL = '<svg viewBox="0 0 24 24"><path d="M12 3a6 6 0 0 0-6 6v3.6L4.4 15.2A1 1 0 0 0 5.3 17h13.4a1 1 0 0 0 .9-1.8L18 12.6V9a6 6 0 0 0-6-6zm-2.4 15.5a2.5 2.5 0 0 0 4.8 0z"/></svg>';
const CHECK = '<svg viewBox="0 0 24 24"><path d="M9.5 16.2 5.3 12l-1.4 1.4 5.6 5.6L20.1 8.4 18.7 7z"/></svg>';

export function createOverlay2(root) {
  // ---------------- chrome
  h('div', 'bg', '', root);
  const warm = h('div', 'warm', '', root);
  h('div', 'vignette', '', root);
  // White under the lower text, so the scale fades out where the numbers sit.
  const scrim = h('div', 'wscrim', '', root);
  const brand = h('div', 'brand', '', root);
  wordmark(brand, 'brand-wm');
  h('span', 'brand-ar', 'مقدار', brand);

  // ---------------- question
  const ask = block(root, 'ask', [['ar', 'أيّهما فيه سعراتٌ أكثر؟'], ['en serif', 'Which one has more calories?']], 0.16);
  const askNames = [BANANA, BISCUIT].map((r) => h('div', 'ask-name', `<b class="ar">${r.foodAr}</b><i class="en">${r.food}</i>`, root));

  // ---------------- weigh both
  const weigh = h('div', 'weigh', '', root);
  const wNum = locked(weigh, 'num');
  h('span', 'unit', 'g', weigh);
  const answer = (r) => {
    const e = h('div', 'answer', '', root);
    h('div', 'kc', `<b class="num">${r.kcal}</b><span>kcal</span>`, e);
    h('div', 'who', `<span class="ar">${r.foodAr} · ${r.grams} غ</span><span class="en">${r.food} · ${r.grams} g · <em>Gemini estimate</em></span>`, e);
    return e;
  };
  const ansB = answer(BANANA);
  const ansC = answer(BISCUIT);
  const weighNote = block(root, 'weigh-head', [['ar', 'لنَزِنهما'], ['en serif', 'Let’s weigh them.']]);

  // ---------------- compare
  const cmpHead = block(root, 'cmp-head', [['ar', 'الحجم يخدع. الغرام لا.'], ['en serif', 'Size fools the eye. Grams don’t.']], 0.16);
  const cmpNote = block(root, 'cmp-note', [
    ['ar', 'غرامًا بغرام، في البسكويت سعرات تفوق الموز بأكثر من ٧ مرّات'],
    ['en', 'Gram for gram, the biscuit has more than 7 times the calories.'],
  ]);
  const per = (v, cls) => h('div', `per ${cls}`, `<b>${v}</b><span class="en">kcal in 100 g</span><span class="ar">سعرة في ١٠٠ غ</span>`, root);
  const perB = per(PER100.banana, 'b');
  const perC = per(PER100.biscuit, 'c');
  const foodLab = (r, cls) => h('div', `foodlab ${cls}`, `<b class="ar">${r.foodAr}</b><span>${r.grams} g · ${r.kcal} kcal</span>`, root);
  const labB = foodLab(BANANA, 'b');
  const labC = foodLab(BISCUIT, 'c');

  // ---------------- plate
  const plateHead = block(root, 'plate-head', [['ar', 'صنفٌ بعد صنف'], ['en serif', 'One food at a time, each weighed on its own.']], 0.14);
  const total = h('div', 'total', '', root);
  const totalNum = locked(total, 'num');
  h('span', 'unit', 'g', total);
  const delta = h('div', 'delta', '', root);
  const rest = h('div', 'rest', '<span class="ar">يُسجَّل بعد ٥ ثوانٍ من الثبات</span><span class="en">Recorded after 5 seconds at rest</span>', root);
  const chips = h('div', 'chips', '', root);
  const chipEls = PLATE.map((p, i) => h('div', 'chip', `<i class="c${i}"></i><b>${i + 1}</b><span>${i ? '+' : ''}${p.grams} g</span>`, chips));
  const doneCard = h('div', 'done', `<div class="ar">طبقٌ واحد، ثلاثة أصناف</div><div class="en serif">One plate, three foods.</div>
    <p class="en">All three photos go to Gemini in one request, which names the whole meal.</p>`, root);

  // ---------------- link
  const linkHead = block(root, 'link-head', [['ar', 'امسح الرمز مرّة واحدة'], ['en serif', 'Scan the code once.']], 0.14);
  const farHead = block(root, 'far-head', [['ar', 'ثم استخدمه من أي مكان'], ['en serif', 'Then use the scale from any network.'], ['en small', 'Your phone and the scale need no shared Wi-Fi.']], 0.14);

  // ---------------- day
  const clock = h('div', 'clock', '', root);
  const clockNum = locked(clock, 'num');
  const dayHead = block(root, 'day-head', [['ar', 'يذكّرك فقط إن نسيت'], ['en serif', 'Reminders only for meals you haven’t logged.']], 0.14);
  const now = h('div', 'now', '', root);
  const hourLabels = [0, 6, 12, 18].map((hh) => h('div', 'hl', String(hh).padStart(2, '0'), root));
  const MEALS = [
    { h: 8, logAt: 8.2, ar: 'فطور', en: 'Breakfast' },
    { h: 14, logAt: 15.3, ar: 'غداء', en: 'Lunch' },
    { h: 20, logAt: 20.3, ar: 'عشاء', en: 'Dinner' },
  ];
  const mealEls = MEALS.map((m) => h('div', 'meal', `<i>${CHECK}</i><span class="ar">${m.ar}</span><span class="en">${m.en}</span>`, root));
  const notif = h('div', 'notif', `<i>${BELL}</i><div><b class="en">Miqdar · 14:00</b><span class="ar">لم تسجّل غداءك بعد</span><span class="en">You haven’t logged lunch yet.</span></div>`, root);
  const noRem = h('div', 'norem', `<b class="en">22:00</b><span class="ar">لا تذكير: العشاء مسجّل</span><span class="en">No reminder: dinner is already logged.</span>`, root);

  // ---------------- outro
  const cta = block(root, 'cta2', [['ar big', 'جرّبه الآن'], ['ar', 'ضع طعامك على الميزان، واعرف ما فيه'], ['en', 'Try it now. Put your food on the scale.']], 0.16);
  const curtain = h('div', 'curtain', '', root);

  const place = (e, p, dx = 0, dy = 0) => { if (p) { e.style.left = `${(p.x + dx).toFixed(1)}px`; e.style.top = `${(p.y + dy).toFixed(1)}px`; } };

  // ---------------------------------------------------------------- per frame
  return function update(t, s) {
    // chrome
    fadeEl(curtain, Math.max(1 - prog(t, ...K2.dawn), prog(t, ...K2.fade)), null);
    curtain.style.visibility = 'visible';
    fadeEl(brand, env(t, 1.6, 2.6, 88.6, 89.6) * (1 - env(t, 55.4, 56.2, 79.6, 80.4)), null);
    // warm light at sunrise and sunset over the dial
    const hh = s.dial?.h ?? 12;
    const warmK = t > 64 && t < 80 ? Math.max(1 - seg(hh, 6, 9), seg(hh, 17, 21)) * env(t, 64, 65, 79, 80) : 0;
    fadeEl(warm, warmK * 0.55, null);
    fadeEl(scrim, Math.max(env(t, K2.plateCam[0] + 0.8, K2.plateCam[1], K2.plateOut[0], K2.plateOut[1]), env(t, K2.toScreen[0] + 0.6, K2.toScreen[1], K2.away[0] + 0.3, K2.away[0] + 1.2)), null);

    // question
    ask(t, K2.question[0], K2.question[1]);
    const nk = env(t, 2.6, 3.4, 7.6, 8.2);
    askNames.forEach((e, i) => {
      place(e, i ? s.qBiscuit : s.qBanana);
      fadeEl(e, nk, `translate(-50%, ${((1 - prog(t, 2.6 + i * 0.15, 3.4 + i * 0.15, ease.outQuart)) * 16).toFixed(1)}px)`);
    });
    weighNote(t, 8.6, 10.4);

    // weigh: grams while it settles, then the calories
    const bl = K2.bananaFly[1];
    const cl = K2.biscuitFly[1];
    let wOn = 0;
    if (t < 17) { wOn = env(t, bl - 0.4, bl, K2.bananaFlash + 0.6, K2.bananaFlash + 1.1); wNum(reading(t, bl, BANANA.grams)); } else { wOn = env(t, cl - 0.4, cl, K2.biscuitFlash + 0.6, K2.biscuitFlash + 1.1); wNum(reading(t, cl, BISCUIT.grams)); }
    fadeEl(weigh, wOn, null);
    const aB = env(t, K2.bananaResult, K2.bananaResult + 0.5, K2.bananaOff[0], K2.bananaOff[0] + 0.5);
    fadeEl(ansB, aB, `translateY(${((1 - prog(t, K2.bananaResult, K2.bananaResult + 0.7, ease.outQuart)) * 30).toFixed(1)}px)`);
    const aC = env(t, K2.biscuitResult, K2.biscuitResult + 0.5, K2.biscuitOff[0], K2.biscuitOff[0] + 0.5);
    fadeEl(ansC, aC, `translateY(${((1 - prog(t, K2.biscuitResult, K2.biscuitResult + 0.7, ease.outQuart)) * 30).toFixed(1)}px)`);

    // compare
    cmpHead(t, K2.compareHead[0], K2.compareOut[0] - 0.2);
    cmpNote(t, K2.compareHead[0] + 0.9, K2.compareOut[0] - 0.2);
    const out = 1 - prog(t, K2.compareOut[0] - 0.3, K2.compareOut[0] + 0.2);
    const nB = Math.round(PER100.banana / 10);
    const nC = Math.round(PER100.biscuit / 10);
    const pb = prog(t, K2.coins[0] + nB * 0.052, K2.coins[0] + nB * 0.052 + 0.5, ease.outQuart);
    const pc = prog(t, K2.coins[0] + nC * 0.052, K2.coins[0] + nC * 0.052 + 0.5, ease.outQuart);
    place(perB, s.colB, 0, -14);
    place(perC, s.colC, 0, -14);
    fadeEl(perB, pb * out, `translate(-50%, calc(-100% + ${((1 - pb) * 20).toFixed(1)}px))`);
    fadeEl(perC, pc * out, `translate(-50%, calc(-100% + ${((1 - pc) * 20).toFixed(1)}px))`);
    const lk = prog(t, K2.wide[1] - 0.6, K2.wide[1] + 0.2, ease.outQuart);
    place(labB, s.bananaLow, 0, 0);
    place(labC, s.biscuitLow, 0, 0);
    fadeEl(labB, lk * out, 'translate(-50%, 0)');
    fadeEl(labC, lk * out, 'translate(-50%, 0)');

    // plate
    plateHead(t, K2.plateCam[1] - 0.6, K2.plateOut[0] - 0.4);
    const pOn = env(t, K2.rice[0], K2.rice[0] + 0.4, K2.plateOut[0] - 0.3, K2.plateOut[0] + 0.3);
    fadeEl(total, pOn, null);
    totalNum(s.plateGrams ?? 0);
    // the newest addition, by itself
    const adds = s.added ?? [0, 0, 0];
    let di = -1;
    if (t >= K2.salad[0] + 0.35) di = 2; else if (t >= K2.chicken[1]) di = 1; else if (t >= K2.rice[0]) di = 0;
    if (di >= 0) delta.innerHTML = `<span class="en">${di ? 'Added' : 'Food 1'}</span><b>${di ? '+' : ''}${adds[di]} g</b><span class="ar">${di ? 'أُضيف' : 'الصنف ١'}</span>`;
    fadeEl(delta, pOn * (t < K2.done ? 1 : 1 - prog(t, K2.done, K2.done + 0.4)), null);
    const restOn = Math.max(...[K2.ring1, K2.ring2, K2.ring3].map(([a, b]) => env(t, a - 0.2, a + 0.2, b, b + 0.4)));
    fadeEl(rest, restOn, null);
    vis(chips, t > K2.ring1[1] - 0.2 && t < K2.plateOut[1]);
    const rings = [K2.ring1, K2.ring2, K2.ring3];
    chipEls.forEach((c, i) => {
      const k = prog(t, rings[i][1], rings[i][1] + 0.6, ease.outQuart);
      const m = prog(t, K2.done, K2.done + 0.7, ease.inOut);
      fadeEl(c, k * (1 - m), `translateY(${((1 - k) * 24 - m * 30).toFixed(1)}px) scale(${lerp(1, 0.9, m)})`);
    });
    const dk = prog(t, K2.done + 0.8, K2.done + 1.6, ease.outQuart);
    fadeEl(doneCard, dk * (1 - prog(t, K2.plateOut[0] - 0.3, K2.plateOut[0] + 0.2)), `translateY(${((1 - dk) * 30).toFixed(1)}px)`);

    // link
    linkHead(t, K2.phoneIn[0] + 0.2, K2.away[0] + 0.2);
    farHead(t, K2.away[1] - 1.0, K2.linkOut[0] - 0.2);

    // day
    const dOn = env(t, K2.dayIn[0] + 0.6, K2.dayIn[1] + 0.8, K2.dayOut[0] - 0.4, K2.dayOut[0] + 0.3);
    fadeEl(clock, dOn, null);
    const hr = s.dial?.h ?? 6;
    clockNum(`${String(Math.floor(hr)).padStart(2, '0')}:${String(Math.floor((hr % 1) * 60 / 10) * 10).padStart(2, '0')}`);
    dayHead(t, K2.dayIn[1] + 0.6, K2.dayOut[0] - 0.6);
    if (s.dial) {
      place(now, s.dial.tip);
      fadeEl(now, dOn * prog(t, K2.sun[0], K2.sun[0] + 0.5), 'translate(-50%, -50%)');
      hourLabels.forEach((e, i) => { place(e, s.dial.hours[i]); fadeEl(e, dOn, 'translate(-50%, -50%)'); });
      mealEls.forEach((e, i) => {
        place(e, s.dial.meals[i]);
        const m = MEALS[i];
        const shown = prog(t, tAtHour(m.h) - 0.5, tAtHour(m.h), ease.outQuart);
        e.classList.toggle('logged', hr >= m.logAt);
        fadeEl(e, dOn * shown, `translate(-50%, -50%) scale(${lerp(0.8, 1, shown).toFixed(3)})`);
      });
      const nOn = env(t, tAtHour(14), tAtHour(14) + 0.35, tAtHour(15.3) - 0.2, tAtHour(15.3) + 0.2);
      fadeEl(notif, nOn * dOn, `translateY(${((1 - prog(t, tAtHour(14), tAtHour(14) + 0.5, ease.outQuart)) * -40).toFixed(1)}px)`);
      const rOn = env(t, tAtHour(22), tAtHour(22) + 0.4, K2.dayOut[0] - 0.3, K2.dayOut[0] + 0.2);
      fadeEl(noRem, rOn * dOn, `translateY(${((1 - prog(t, tAtHour(22), tAtHour(22) + 0.5, ease.outQuart)) * -30).toFixed(1)}px)`);
    } else {
      [now, ...hourLabels, ...mealEls, notif, noRem].forEach((e) => vis(e, false));
    }

    // outro
    cta(t, K2.cta[0], K2.fade[0] - 0.2);
  };
}
