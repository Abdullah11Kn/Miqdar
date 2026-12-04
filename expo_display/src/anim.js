// Time helpers. The whole display is a pure function of t (seconds into the loop), so any moment can be
// shown again exactly: for screenshots, for rehearsing, and for rendering the backup video frame by frame.

export const STAGE_W = 1080;
export const STAGE_H = 1920;

// Scene windows, in seconds, for the debug readout and the number keys.
export const T = {
  intro: [0, 10],
  problem: [10, 19.4],
  weigh: [19.4, 28.6],
  understand: [28.6, 40],
  plate: [40, 49.5],
  gulf: [49.5, 58.2],
  life: [58.2, 69.9],
  outro: [69.9, 80],
};
export const LOOP = 80;

// Every moment the 3D world and the text must agree on lives here, so they cannot drift apart.
export const K = {
  introOut: [8.8, 10.0],
  dishIn: [10.0, 11.2],
  h1: [10.4, 14.6],
  guesses: [11.2, 14.6],
  h2: [14.9, 18.0],
  scaleUp: [17.2, 19.4],
  dishTilt: [17.6, 20.2],
  land: 21.0,
  h3: [19.4, 28.0],
  flash: 23.6,
  capCaption: [23.9, 28.0],
  weighOut: [27.6, 28.8],
  particles: [28.6, 32.6],
  h4: [28.9, 39.2],
  name: 32.7,
  formula: 33.6,
  result: 34.4,
  speed: 35.8,
  understandOut: [39.2, 40.0],
  plateUp: [40.2, 41.6],
  h5: [40.4, 48.6],
  food1Land: 42.2,
  arc1: [43.3, 44.3],
  food2Land: 45.4,
  arc2: [46.5, 47.5],
  plateOut: [48.4, 49.2],
  ringIn: [49.4, 51.0],
  h6: [49.8, 57.2],
  ringOut: [57.2, 58.2],
  beatA: [58.2, 62.1],
  beatB: [62.1, 66.0],
  beatC: [66.0, 69.9],
  outroIn: [69.8, 71.6],
  cta: [71.4, 78.6],
  credits: [72.6, 78.6],
  fade: [78.6, 80.0],
};

// Real Gemini's answer for a saleeg photo in this project's test runs on the simulated scale (AGENTS.md change log,
// 2026-11-04 and 2026-11-05): saleeg, 240 g, 336 kcal. The mixed plate shows weights only, because its photos are not of a real run.
export const SALEEG = { grams: 240, kcal: 336 };
export const PLATE = { first: 200, second: 85 };

export const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
export const lerp = (a, b, k) => a + (b - a) * k;
/** 0 before a, 1 after b, linear between. */
export const seg = (t, a, b) => clamp((t - a) / (b - a));

// The app's motion has no bounce or overshoot (docs/DESIGN.md, Motion). These follow that.
export const ease = {
  linear: (k) => k,
  out: (k) => 1 - Math.pow(1 - k, 3),
  outQuart: (k) => 1 - Math.pow(1 - k, 4),
  in: (k) => k * k * k,
  inOut: (k) => (k < 0.5 ? 4 * k * k * k : 1 - Math.pow(-2 * k + 2, 3) / 2),
  // "travel": for things that cross the screen, the same both ways.
  travel: (k) => (k < 0.5 ? 16 * k ** 5 : 1 - Math.pow(-2 * k + 2, 5) / 2),
};

/** Eased progress from a to b. */
export const prog = (t, a, b, e = ease.inOut) => e(seg(t, a, b));

/** An envelope: rises a→b, holds, falls c→d. */
export function env(t, a, b, c, d, e = ease.inOut) {
  if (t <= a || t >= d) return 0;
  if (t < b) return e(seg(t, a, b));
  if (t <= c) return 1;
  return 1 - e(seg(t, c, d));
}

/** A weighed reading: rises to the value, wobbles a little less each time, then rests. */
export function reading(t, start, value, from = 0) {
  if (t <= start) return from;
  const rise = 0.9;
  const k = seg(t, start, start + rise);
  let v = lerp(from, value, ease.outQuart(k));
  const after = t - start - rise * 0.6;
  if (after > 0 && after < 1.1) {
    v += Math.sin(after * 19) * 2.2 * Math.exp(-after * 4);
  }
  return Math.round(v);
}

/** True once a reading started at `start` has come to rest. */
export const settled = (t, start) => t >= start + 1.6;
