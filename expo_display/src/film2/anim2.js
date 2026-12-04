// Film 2's timeline: a white film, the opposite of film 1's black. Everything is a function of t, as in film 1.

export const LOOP2 = 92;

export const T2 = {
  question: [0, 8.4],
  weigh: [8.4, 23],
  compare: [23, 31],
  plate: [31, 50],
  link: [50, 64],
  day: [64, 80],
  outro: [80, 92],
};

export const K2 = {
  dawn: [0.1, 1.5],            // black to white
  question: [1.6, 7.8],
  // the banana
  crane: [8.2, 10.8],
  bananaFly: [8.6, 10.6],      // lands at [1]
  bananaFlash: 12.4,
  bananaResult: 14.2,
  bananaOff: [15.4, 16.8],
  // the biscuits
  biscuitFly: [15.9, 17.6],
  biscuitFlash: 19.3,
  biscuitResult: 21.0,
  biscuitOff: [22.2, 23.6],
  // the columns
  wide: [22.4, 24.8],
  coins: [24.6, 27.2],
  compareHead: [26.8, 30.4],
  compareOut: [30.2, 31.2],
  // the plate, food by food
  plateCam: [30.6, 32.6],
  rice: [34.0, 34.75],        // the apple falls; lands at [1]
  ring1: [35.1, 37.3],
  chicken: [37.9, 38.6],      // the kiwi
  ring2: [38.8, 41.0],
  salad: [41.5, 42.4],        // the lychees, one after another
  ring3: [42.6, 44.8],
  done: 45.6,
  plateOut: [49.2, 50.0],
  // the phone
  toScreen: [49.6, 51.8],
  phoneIn: [51.4, 53.2],
  scan: [53.2, 54.2],
  linked: 54.2,
  away: [55.2, 58.6],
  linkOut: [63.0, 64.0],
  // the day
  dayIn: [64.0, 65.0],
  sun: [64.6, 78.6],           // 06:00 to 23:00
  dayOut: [79.0, 80.0],
  // outro
  outroIn: [80.0, 82.0],
  cta: [82.6, 89.6],
  fade: [90.0, 91.6],
};

// The day: the sun's clock hour as a function of t, and the moments the text marks.
export const DAY = { h0: 6, h1: 23 };
export const hourAt = (t) => {
  const k = Math.min(1, Math.max(0, (t - K2.sun[0]) / (K2.sun[1] - K2.sun[0])));
  // a little slower around the marked hours would be fussy; keep it even
  return DAY.h0 + (DAY.h1 - DAY.h0) * k;
};
export const tAtHour = (h) => K2.sun[0] + ((h - DAY.h0) / (DAY.h1 - DAY.h0)) * (K2.sun[1] - K2.sun[0]);

// Real readings from the real scale, both analysed by Gemini:
// the banana on 2026-11-15 (185 g, 107 kcal; only its calories are on record),
// the orange-flavoured biscuit on 2026-11-05 (34 g, 146 kcal, carbs 19.7, protein 1.8, fat 6.7, sugar 9.1).
export const BANANA = { food: 'Banana', foodAr: 'موز', grams: 185, kcal: 107 };
export const BISCUIT = { food: 'Orange biscuit', foodAr: 'بسكويت بالبرتقال', grams: 34, kcal: 146, carbs: 19.7, protein: 1.8, fat: 6.7, sugar: 9.1 };
// Calories per 100 g, worked out from those readings: 57.8 and 429.4, a ratio of 7.4.
export const PER100 = { banana: Math.round((BANANA.kcal / BANANA.grams) * 100), biscuit: Math.round((BISCUIT.kcal / BISCUIT.grams) * 100) };

// The plate is an illustration of how additions are weighed; its weights are examples and it shows no calories.
export const PLATE = [
  { grams: 180 },   // an apple
  { grams: 75 },    // a kiwi
  { grams: 60 },    // four lychees
];
