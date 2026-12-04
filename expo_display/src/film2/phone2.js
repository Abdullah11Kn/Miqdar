// The phone's screen in film 2: scanning the scale's code, then the live weight from the scale, linked.
// Deliberately not a copy of the app's screens: only the camera frame, a status and the number.
import * as THREE from 'three';
import { QR } from '../screen.js';

const UI = "'Thmanyah Sans'";
const DISPLAY = "'Thmanyah Serif Display'";

export function createPhoneScreen(renderer) {
  const W = 600;
  const H = 1280;
  const canvas = document.createElement('canvas');
  canvas.width = W;
  canvas.height = H;
  const g = canvas.getContext('2d');
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = renderer.capabilities.getMaxAnisotropy();
  let last = '';
  const text = (x, y, s, size, fill, align = 'center', weight = 700, family = UI) => {
    g.font = `${weight} ${size}px ${family}`;
    g.fillStyle = fill;
    g.textAlign = align;
    g.textBaseline = 'middle';
    g.fillText(s, x, y);
  };

  function draw(s) {
    const key = JSON.stringify(s);
    if (key === last) return;
    last = key;
    if (s.screen === 'scan') {
      // the camera's view: the scale's dark screen, the code on it, a frame closing in
      const gr = g.createLinearGradient(0, 0, 0, H);
      gr.addColorStop(0, '#2b2b2b');
      gr.addColorStop(1, '#0d0d0d');
      g.fillStyle = gr;
      g.fillRect(0, 0, W, H);
      const size = 300;
      const x0 = (W - size) / 2;
      const y0 = 420;
      g.fillStyle = '#ffffff';
      g.beginPath(); g.roundRect(x0, y0, size, size, 18); g.fill();
      const n = QR.length;
      const cell = (size - 40) / n;
      g.fillStyle = '#000';
      QR.forEach((row, ry) => row.forEach((on, rx) => { if (on) g.fillRect(x0 + 20 + rx * cell, y0 + 20 + ry * cell, cell + 0.5, cell + 0.5); }));
      const pad = 70 - 50 * s.k;
      const c = s.k >= 0.98 ? '#3ECB7F' : '#ffffff';
      g.strokeStyle = c;
      g.lineWidth = 10;
      g.lineCap = 'round';
      const fx0 = x0 - pad;
      const fy0 = y0 - pad;
      const fs = size + pad * 2;
      const arm = 60;
      [[fx0, fy0, 1, 1], [fx0 + fs, fy0, -1, 1], [fx0, fy0 + fs, 1, -1], [fx0 + fs, fy0 + fs, -1, -1]].forEach(([x, y, dx, dy]) => {
        g.beginPath(); g.moveTo(x + dx * arm, y); g.lineTo(x, y); g.lineTo(x, y + dy * arm); g.stroke();
      });
      text(W / 2, 230, 'Link a Scale', 52, '#ffffff', 'center', 700, DISPLAY);
      text(W / 2, 300, 'Scan the code on its screen', 30, '#c8c8c8', 'center', 400);
    } else {
      g.fillStyle = '#ffffff';
      g.fillRect(0, 0, W, H);
      text(48, 150, 'Miqdar', 44, '#111312', 'left', 700, DISPLAY);
      // linked pill
      g.fillStyle = '#F3F3F1';
      g.beginPath(); g.roundRect(48, 230, 504, 84, 42); g.fill();
      g.fillStyle = '#22A862';
      g.beginPath(); g.arc(92, 272, 12, 0, Math.PI * 2); g.fill();
      text(118, 272, 'Linked to miqdar-1', 30, '#111312', 'left', 700);
      // the live weight, big
      const w = String(s.weight ?? 0);
      g.font = `700 230px ${UI}`;
      const numW = g.measureText(w).width;
      g.font = `500 80px ${UI}`;
      const uW = g.measureText('g').width;
      const x = (W - numW - 18 - uW) / 2;
      text(x, 640, w, 230, '#111312', 'left', 700);
      text(x + numW + 18, 680, 'g', 80, '#5C5F5D', 'left', 500);
      text(W / 2, 800, 'Live from the scale', 32, '#5C5F5D', 'center', 400);
      g.fillStyle = '#F3F3F1';
      g.beginPath(); g.roundRect(48, 980, 504, 140, 32); g.fill();
      text(W / 2, 1030, 'Works from any network', 30, '#111312', 'center', 700);
      text(W / 2, 1074, 'No shared Wi-Fi needed', 26, '#5C5F5D', 'center', 400);
      // a moment of green when it links
      if (s.fresh < 9) {
        g.fillStyle = `rgba(34,168,98,${(0.25 * (1 - s.fresh / 9)).toFixed(3)})`;
        g.fillRect(0, 0, W, H);
      }
    }
    // the status bar
    const dark = s.screen !== 'scan';
    const ink = dark ? '#111312' : '#ffffff';
    text(70, 52, '9:41', 30, ink, 'left', 700);
    g.fillStyle = ink;
    [0, 1, 2, 3].forEach((i) => { g.beginPath(); g.roundRect(500 + i * 11, 60 - 8 - i * 4, 7, 8 + i * 4, 2); g.fill(); });
    tex.needsUpdate = true;
  }
  return { texture: tex, draw };
}
