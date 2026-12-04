// The scale's touchscreen, drawn the way app.py draws it (draw_screen: 640 × 480, same colors, sizes and layout),
// at twice the size, onto a texture for the 3D scale. Redrawn only when what it shows changes.
import * as THREE from 'three';

const C = {
  bg: '#000000', surface: '#1A1A1A', sunken: '#2A2A2A', ink: '#FFFFFF', muted: '#9D9D9D',
  primary: '#3ECB7F', accent: '#F3A36B', protein: '#5CC9BC', carbs: '#E6AE5C', fat: '#7FAEEB', sugar: '#F08AAE',
};
const UI = "'Thmanyah Sans'";
const DISPLAY = "'Thmanyah Serif Display'";

/**
 * A QR-like pattern: real finder and timing patterns, with random modules in between, so it reads as a QR at a glance
 * but links to nothing if someone at the expo points a phone at the monitor.
 */
export const QR = (() => {
  const n = 29;
  let seed = 12345;
  const r = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  const m = Array.from({ length: n }, () => Array.from({ length: n }, () => r() > 0.52));
  const finder = (ox, oy) => {
    for (let y = -1; y <= 7; y++) for (let x = -1; x <= 7; x++) {
      const X = ox + x;
      const Y = oy + y;
      if (X < 0 || Y < 0 || X >= n || Y >= n) continue;
      const ring = Math.max(Math.abs(x - 3), Math.abs(y - 3));
      m[Y][X] = ring === 3 || ring <= 1;
    }
  };
  finder(0, 0); finder(n - 7, 0); finder(0, n - 7);
  for (let i = 8; i < n - 8; i++) { m[6][i] = i % 2 === 0; m[i][6] = i % 2 === 0; }
  return m;
})();

export function createScreen(renderer) {
  const W = 640;
  const H = 480;
  const S = 2;
  const canvas = document.createElement('canvas');
  canvas.width = W * S;
  canvas.height = H * S;
  const g = canvas.getContext('2d');
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = renderer.capabilities.getMaxAnisotropy();
  let last = '';

  const round = (x0, y0, x1, y1, r, fill) => {
    g.fillStyle = fill;
    g.beginPath();
    g.roundRect(x0 * S, y0 * S, (x1 - x0) * S, (y1 - y0) * S, r * S);
    g.fill();
  };
  const text = (x, y, s, size, fill = C.ink, anchor = 'center', bold = false, family = UI) => {
    g.font = `${bold ? 700 : 400} ${size * S}px ${family}`;
    g.fillStyle = fill;
    g.textAlign = anchor === 'w' ? 'left' : anchor === 'e' ? 'right' : 'center';
    g.textBaseline = 'middle';
    g.fillText(s, x * S, y * S);
  };
  const button = (x0, x1, label, kind = 'secondary', size = 20, y0 = 388, y1 = 460) => {
    const [fill, ink] = kind === 'main' ? [C.ink, C.bg] : [C.surface, C.ink];
    round(x0, y0, x1, y1, (y1 - y0) / 2, fill);
    text((x0 + x1) / 2, (y0 + y1) / 2, label, size, ink, 'center', true);
  };
  const locked = (x, y, value, size, fill) => {
    for (const ch of value) {
      const cell = (/\d/.test(ch) ? 0.66 : 0.42) * size;
      text(x + cell / 2, y, ch, size, fill, 'center', true);
      x += cell;
    }
    return x;
  };

  /** state: {screen: 'weigh'|'analyzing'|'result', weight, stable, status, r: reading} */
  function draw(s) {
    const key = JSON.stringify(s);
    if (key === last) return;
    last = key;
    const M = 20;
    g.fillStyle = C.bg;
    g.fillRect(0, 0, canvas.width, canvas.height);
    // header
    text(M, 34, 'Miqdar', 24, C.ink, 'w', true, DISPLAY);
    const status = s.status ?? 'Scale ready';
    const statusEnd = W - M - 84 - 16;
    text(statusEnd, 34, status, 15, C.muted, 'e', true);
    g.font = `700 ${15 * S}px ${UI}`;
    const dot = statusEnd - g.measureText(status).width / S - 8;
    round(dot - 8, 30, dot, 38, 4, C.primary);
    button(W - M - 84, W - M, 'Exit', 'secondary', 15, 14, 54);

    if (s.screen === 'weigh') {
      const num = String(Math.round(s.weight));
      const size = 150;
      const numW = [...num].reduce((a, c) => a + (/\d/.test(c) ? 0.66 : 0.42) * size, 0);
      const x0 = (W - (numW + 10 + 24)) / 2;
      const end = locked(x0, 158, num, size, C.ink);
      text(end + 10, 158 + 0.375 * (size - 48), 'g', 48, C.muted, 'w', true);
      text(W / 2, 278, s.stable ? 'Stable. Capture when ready' : 'Zero the empty plate, then add food', 18, C.muted);
      button(M, 140, 'Zero');
      button(152, 398, 'Add Next Food');
      button(410, W - M, 'Capture', 'main', 24);
    } else if (s.screen === 'analyzing') {
      text(W / 2, 170, 'Analyzing…', 44, C.ink, 'center', true, DISPLAY);
      text(W / 2, 230, `${Math.round(s.weight)} g`, 24, C.muted, 'center', true);
      for (let i = 0; i < 3; i++) {
        const x = W / 2 - 30 + i * 24;
        round(x, 280, x + 12, 292, 6, i === (s.frame ?? 0) ? C.ink : C.sunken);
      }
    } else if (s.screen === 'result') {
      const r = s.r;
      text(W / 2, 92, r.food, 32, C.ink, 'center', true, DISPLAY);
      text(W / 2, 148, `${r.kcal} kcal`, 48, C.ink, 'center', true);
      text(W / 2, 192, `${r.grams} g  ·  Gemini estimate`, 17, C.accent, 'center', true);
      const tiles = [['Carbs', r.carbs, C.carbs], ['Protein', r.protein, C.protein], ['Fat', r.fat, C.fat], ['Sugar', r.sugar, C.sugar]];
      // Film 2's banana has only its calories on record: draw no tiles rather than invent values.
      if (r.carbs != null) tiles.forEach(([lab, val, dc], i) => {
        const x0 = M + (i % 2) * 306;
        const y0 = 214 + Math.floor(i / 2) * 72;
        round(x0, y0, x0 + 294, y0 + 64, 12, C.surface);
        round(x0 + 16, y0 + 28, x0 + 24, y0 + 36, 4, dc);
        text(x0 + 34, y0 + 32, lab, 19, C.muted, 'w');
        text(x0 + 278, y0 + 32, `${val.toFixed(1)} g`, 28, C.ink, 'e', true);
      });
      button(M, 300, 'Review on Phone', 'secondary', 20);
      button(312, W - M, 'Save to Diary', 'main', 24);
    } else if (s.screen === 'link') {
      // app.py's link screen: the QR on a white card, the steps beside it.
      const size = 248;
      const top = 74;
      const left = M;
      round(left, top, left + size, top + size, 16, C.ink);
      const n = QR.length;
      const cell = Math.floor((size - 32) / n);
      const sx = left + (size - cell * n) / 2;
      const sy = top + (size - cell * n) / 2;
      g.fillStyle = C.bg;
      QR.forEach((row, ry) => row.forEach((on, rx) => { if (on) g.fillRect((sx + rx * cell) * S, (sy + ry * cell) * S, (cell - 1) * S, (cell - 1) * S); }));
      const x = left + size + 24;
      let lines;
      if (s.linked) {
        round(x, 82, x + 12, 94, 6, C.primary);
        text(x + 22, 88, 'A phone is linked', 24, C.ink, 'w', true, DISPLAY);
        lines = ['It works from any network.', 'To use another phone,', 'scan this code with it:', 'the new phone takes over.'];
      } else {
        text(x, 88, 'Link your phone', 26, C.ink, 'w', true, DISPLAY);
        lines = ['1. Open Miqdar on your phone', '2. Tap "Scale not connected"', '3. Link a Scale, then scan', 'Works from any network.'];
      }
      lines.forEach((l, i) => text(x, 136 + i * 30, l, 17, i === 3 && !s.linked ? C.muted : C.ink, 'w'));
      text(x, 270, 'Or type', 14, C.muted, 'w');
      text(x, 294, 'miqdar-1  4F7K2 9QXT8', 19, C.ink, 'w', true);
      button(M, W - M, 'Back', 'main', 22);
    }
    tex.needsUpdate = true;
  }

  return { texture: tex, draw, aspect: W / H };
}
