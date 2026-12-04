// Time helpers and the film's timeline. The whole display is a pure function of t (seconds into the loop),
// so any moment can be drawn again exactly: for screenshots, for rehearsing, and for the video, frame by frame.

export const STAGE_W = 1080;
export const STAGE_H = 1920;
export const LOOP = 100;

// Acts, for the debug readout and the number keys.
export const T = {
  logo: [0, 8],
  word: [8, 15],
  reveal: [15, 29],
  inside: [29, 42],
  weigh: [42, 54],
  see: [54, 61],
  know: [61, 76],
  life: [76, 89],
  outro: [89, 100],
};

// Every moment the 3D and the text must agree on. Change timings here only.
export const K = {
  // logo
  starFall: [1.3, 2.6],
  logoOut: [6.9, 8.0],
  // the word
  wordIn: 8.3,
  defIn: 9.4,
  gramIn: 11.6,
  wordOut: 14.3,
  // the scale, revealed
  rimOn: [14.8, 17.0],
  keyOn: [16.2, 18.6],
  revealHead: [18.2, 28.2],
  // inside
  xray: [29.4, 31.0],
  spread: [30.4, 32.6],
  callouts: [32.2, 39.6],
  collapse: [39.6, 41.4],
  // weigh
  chapter: [42.2, 75.6],
  weighHead: [42.4, 53.4],
  drop: [43.4, 44.5],     // the pomegranate falls; lands at drop[1]
  flash: 48.3,
  // see: the scale's own camera
  povCut: 54.0,
  scan: [54.6, 56.6],
  seeHead: [54.4, 60.6],
  label: 56.4,
  // know
  knowHead: [61.2, 75.4],
  peel: [62.0, 63.6],     // the rind turns to glass
  edibleNote: [62.6, 65.8],
  fly88: [64.8, 66.8],
  hold88: [66.8, 70.2],
  flyBars: [70.2, 72.0],
  holdBars: [72.0, 75.2],
  speed: [72.8, 75.2],
  knowOut: [75.2, 76.0],
  // life
  dishes: [76.0, 80.2],
  beats: [[80.0, 83.1], [83.1, 86.1], [86.1, 89.2]],
  // outro
  outroIn: [89.0, 91.0],
  cta: [91.0, 98.0],
  fade: [98.0, 99.6],
};

// The real reading from the real scale, photographed by Abdullah on 2026-12-04: a pomegranate on the plate,
// analysed by Gemini. These are the only food numbers the film shows.
export const READING = {
  food: 'Pomegranate', foodAr: 'رمّان', grams: 211, kcal: 88,
  carbs: 20.1, protein: 1.8, fat: 1.3, sugar: 14.8,
};

export const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
export const lerp = (a, b, k) => a + (b - a) * k;
/** 0 before a, 1 after b, linear between. */
export const seg = (t, a, b) => clamp((t - a) / (b - a));

// No bounce or overshoot, as in the app (docs/DESIGN.md, Motion).
export const ease = {
  linear: (k) => k,
  out: (k) => 1 - Math.pow(1 - k, 3),
  outQuart: (k) => 1 - Math.pow(1 - k, 4),
  outExpo: (k) => (k >= 1 ? 1 : 1 - Math.pow(2, -10 * k)),
  in: (k) => k * k * k,
  inOut: (k) => (k < 0.5 ? 4 * k * k * k : 1 - Math.pow(-2 * k + 2, 3) / 2),
  // for things that cross the screen
  travel: (k) => (k < 0.5 ? 16 * k ** 5 : 1 - Math.pow(-2 * k + 2, 5) / 2),
};

/** Eased progress from a to b. */
export const prog = (t, a, b, e = ease.inOut) => e(seg(t, a, b));

/** Rises a→b, holds, falls c→d. */
export function env(t, a, b, c, d, e = ease.inOut) {
  if (t <= a || t >= d) return 0;
  if (t < b) return e(seg(t, a, b));
  if (t <= c) return 1;
  return 1 - e(seg(t, c, d));
}

/** A weighed reading: rises to the value, wobbles a little less each time, then rests. */
export function reading(t, start, value, from = 0) {
  if (t <= start) return from;
  const k = seg(t, start, start + 0.9);
  let v = lerp(from, value, ease.outQuart(k));
  const after = t - start - 0.55;
  if (after > 0 && after < 1.1) v += Math.sin(after * 19) * 2.2 * Math.exp(-after * 4);
  return Math.round(v);
}

/** Small deterministic random numbers, so every frame of every run is identical. */
export function rng(seed = 1) {
  let s = seed % 2147483647;
  if (s <= 0) s += 2147483646;
  return () => (s = (s * 16807) % 2147483647) / 2147483647;
}

/** Camera keyframes: [{t, pos, target, fov}], eased between neighbours; equal times make a cut. */
export function track(keys, t) {
  if (t <= keys[0].t) return keys[0];
  for (let i = 1; i < keys.length; i++) {
    const a = keys[i - 1];
    const b = keys[i];
    if (t <= b.t) {
      if (b.t === a.t) return b;
      const k = (b.ease ?? ease.inOut)(seg(t, a.t, b.t));
      return {
        pos: a.pos.map((v, j) => lerp(v, b.pos[j], k)),
        target: a.target.map((v, j) => lerp(v, b.target[j], k)),
        fov: lerp(a.fov, b.fov, k),
      };
    }
  }
  return keys[keys.length - 1];
}
