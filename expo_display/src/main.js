// Starts the display: sizes the stage to the screen, runs the loop, and handles the few keys for rehearsing.
//
// Address options (after #? or ?): t=SECONDS starts there; still=SECONDS draws one frame and stops (for checks);
// speed=N plays faster or slower; debug shows the time and frame rate; quality=N caps pixel density (default 1).
import { createWorld } from './world.js';
import { createOverlay } from './overlay.js';
import { LOOP, T, STAGE_W, STAGE_H } from './anim.js';
import { createWorld2 } from './film2/world2.js';
import { createOverlay2 } from './film2/overlay2.js';
import { LOOP2, T2 } from './film2/anim2.js';

const params = new URLSearchParams(location.search || location.hash.slice(1));
const num = (k, d) => (params.has(k) ? Number(params.get(k)) : d);

const stage = document.getElementById('stage');
const canvas = document.getElementById('gl');
const debugEl = document.getElementById('debug');
if (params.has('debug')) document.body.classList.add('debug');

// The 3D needs the fonts first: the scale's screen and the seeds' number are drawn in Thmanyah.
await Promise.all([
  "700 40px 'Thmanyah Serif Display'", "400 40px 'Thmanyah Sans'", "500 40px 'Thmanyah Sans'", "700 40px 'Thmanyah Sans'",
].map((f) => document.fonts.load(f)));
// Which film: 1 (black, the pomegranate), 2 (white, the banana and the biscuit), or both, one after the other.
// Each built page sets its own default; ?film= overrides it.
const built = window.MIQDAR_FILM && !window.MIQDAR_FILM.startsWith('/*') ? window.MIQDAR_FILM : '1';
const choice = params.get('film') ?? built;
const ids = choice === 'both' ? [1, 2] : [Number(choice) === 2 ? 2 : 1];
const films = [];
for (const id of ids) {
  if (id === 1) {
    films.push({ id, el: document.getElementById('film1'), world: await createWorld(canvas), overlay: createOverlay(document.getElementById('overlay')), loop: LOOP, acts: T });
  } else {
    films.push({ id, el: document.getElementById('film2'), world: await createWorld2(document.getElementById('gl2')), overlay: createOverlay2(document.getElementById('overlay2')), loop: LOOP2, acts: T2 });
  }
}
// One timeline: the films back to back.
let acc = 0;
films.forEach((f) => { f.start = acc; acc += f.loop; });
const TOTAL = acc;
const ACTS = films.flatMap((f) => Object.entries(f.acts).map(([name, [a, b]]) => [`${f.id}:${name}`, [a + f.start, b + f.start]]));
let active = null;

function fit() {
  const s = Math.min(innerWidth / STAGE_W, innerHeight / STAGE_H);
  const x = (innerWidth - STAGE_W * s) / 2;
  const y = (innerHeight - STAGE_H * s) / 2;
  stage.style.left = `${x}px`;
  stage.style.top = `${y}px`;
  stage.style.transform = `scale(${s})`;
  // Draw at the screen's real pixel count, capped so a 4K panel stays smooth on a modest computer.
  const quality = num('quality', 1);
  const ratio = Math.min(s * devicePixelRatio, 2.2) * quality;
  films.forEach((f) => f.world.setSize(STAGE_W, STAGE_H, ratio));
}
addEventListener('resize', fit);
fit();

await document.fonts.ready;

// opts.samples > 1 draws a film-quality frame (soft light, lens, motion blur): for the videos, not live.
function draw(t, opts = {}) {
  t = ((t % TOTAL) + TOTAL) % TOTAL;
  const f = films.find((x) => t >= x.start && t < x.start + x.loop) ?? films[0];
  if (active !== f) {
    films.forEach((x) => x.el.classList.toggle('on', x === f));
    active = f;
  }
  const local = t - f.start;
  if (opts.samples > 1 && f.world.renderFilm) f.world.renderFilm(local, opts.samples, opts.fps ?? 30);
  else f.world.render(local);
  f.overlay(local, f.world.screen);
  return t;
}

// ---------------- clock
const speed = num('speed', 1);
let offset = num('t', 0);
let started = performance.now();
let paused = false;
let pausedAt = 0;
const now = () => (paused ? pausedAt : offset + ((performance.now() - started) / 1000) * speed);
const seek = (t) => {
  offset = ((t % TOTAL) + TOTAL) % TOTAL;
  started = performance.now();
  pausedAt = offset;
};

// For checks and the video: draw any moment on demand.
window.miqdar = { draw, seek, LOOP: TOTAL, ready: true };

if (params.has('still')) {
  draw(num('still', 0));
  document.body.dataset.ready = '1';
} else {
  let frames = 0;
  let fpsT = performance.now();
  let fps = 0;
  const loop = () => {
    const t = draw(now());
    frames++;
    const n = performance.now();
    if (n - fpsT > 1000) { fps = frames; frames = 0; fpsT = n; }
    if (document.body.classList.contains('debug')) {
      const scene = ACTS.find(([, [a, b]]) => t >= a && t < b)?.[0];
      debugEl.textContent = `${t.toFixed(2)} s · ${scene} · ${fps} fps · ${canvas.width}×${canvas.height}`;
    }
    requestAnimationFrame(loop);
  };
  requestAnimationFrame(loop);
  document.body.dataset.ready = '1';
}

// ---------------- full screen, keys, keep the screen awake
async function fullscreen() {
  try { await document.documentElement.requestFullscreen(); } catch { /* the browser refused; F11 works too */ }
}
const startEl = document.getElementById('start');
if (!params.has('still') && !document.fullscreenElement && !params.has('nostart')) {
  document.body.classList.add('ask-start', 'pointer');
}
startEl.addEventListener('click', () => {
  document.body.classList.remove('ask-start', 'pointer');
  fullscreen();
});
// If nobody clicks, the prompt goes away by itself so the display is never left dimmed. F still goes full screen.
setTimeout(() => document.body.classList.remove('ask-start', 'pointer'), 10000);

addEventListener('keydown', (e) => {
  const sceneKeys = ACTS.map(([, span]) => span).slice(0, 9);
  if (e.key === ' ') {
    if (paused) { offset = pausedAt; started = performance.now(); paused = false; } else { pausedAt = now(); paused = true; }
  } else if (e.key === 'ArrowRight') seek(now() + 2);
  else if (e.key === 'ArrowLeft') seek(now() - 2);
  else if (e.key >= '1' && e.key <= String(sceneKeys.length)) seek(sceneKeys[+e.key - 1][0]);
  else if (e.key === 'd' || e.key === 'D') document.body.classList.toggle('debug');
  else if (e.key === 'f' || e.key === 'F') fullscreen();
  else return;
  e.preventDefault();
});

let wake = null;
async function keepAwake() {
  try { wake = await navigator.wakeLock?.request('screen'); } catch { /* not allowed here; set the computer not to sleep */ }
}
keepAwake();
// The browser drops the lock when the page is hidden; take it again when it comes back.
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') keepAwake(); });
