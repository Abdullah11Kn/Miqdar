// Renders a film to an MP4, frame by frame, at film quality (see src/cinema.js).
// Frames are saved to dist/frames-<page>/ first, in chunks, each in a fresh browser: a long render that loses its
// browser carries on from the last saved frame (run the same command again, or it retries by itself).
// Usage: [SAMPLES=48] node tools/render_video.mjs [fps=30] [width=1080] [page=Miqdar-Expo.html]
//   → dist/<page name>-<width>x<height>-<fps>fps.mp4      Needs ffmpeg and Google Chrome.
import { chromium } from 'playwright-core';
import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, writeFileSync, rmSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(dirname(fileURLToPath(import.meta.url)));
const fps = Number(process.argv[2] ?? 30);
const width = Number(process.argv[3] ?? 1080);
const height = Math.round((width * 1920) / 1080);
const pageName = process.argv[4] ?? 'Miqdar-Expo.html';
const samples = Number(process.env.SAMPLES ?? 32);
const CHUNK = 240;
const base = pageName.replace('.html', '');
const out = join(here, 'dist', `${base}-${width}x${height}-${fps}fps.mp4`);
const dir = join(here, 'dist', `frames-${base}-${width}`);
mkdirSync(dir, { recursive: true });
const frameFile = (i) => join(dir, `f${String(i).padStart(5, '0')}.jpg`);

async function openPage() {
  const browser = await chromium.launch({
    executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'],
  });
  const page = await browser.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: width / 1080 });
  await page.goto(pathToFileURL(join(here, 'dist', pageName)).href + '?still=0');
  await page.waitForFunction(() => document.body.dataset.ready === '1', null, { timeout: 120000 });
  return { browser, page };
}

let loop;
{
  const { browser, page } = await openPage();
  loop = await page.evaluate(() => window.miqdar.LOOP);
  await browser.close();
}
const total = Math.round(loop * fps);
const started = Date.now();
let done0 = 0;
for (let i = 0; i < total; i++) if (existsSync(frameFile(i))) done0++;
let tries = 0;
for (;;) {
  const missing = [];
  for (let i = 0; i < total; i++) if (!existsSync(frameFile(i))) missing.push(i);
  if (!missing.length) break;
  if (tries++ > 40) { console.error('Too many browser failures; run again to continue.'); process.exit(1); }
  let session;
  try {
    session = await openPage();
    for (const i of missing.slice(0, CHUNK)) {
      await session.page.evaluate(([t, n, f]) => window.miqdar.draw(t, { samples: n, fps: f }), [i / fps, samples, fps]);
      const jpg = await session.page.screenshot({ type: 'jpeg', quality: 95 });
      writeFileSync(frameFile(i), jpg);
      if (i % (fps * 5) === 0) {
        let done = 0;
        for (let k = 0; k < total; k++) if (existsSync(frameFile(k))) done++;
        const rate = (Date.now() - started) / 1000 / Math.max(1, done - done0);
        console.log(`frame ${i}/${total}, ${done} done, about ${Math.round(rate * (total - done) / 60)} min left`);
      }
    }
  } catch (e) {
    console.log(`The browser stopped (${String(e.message).split('\n')[0]}); starting a new one.`);
  } finally {
    await session?.browser.close().catch(() => {});
  }
}
const ff = spawnSync('ffmpeg', [
  '-y', '-loglevel', 'error', '-framerate', String(fps), '-i', join(dir, 'f%05d.jpg'),
  // H.264 High at a bitrate any PC decodes smoothly at 60 frames a second, a keyframe every 2 s.
  '-c:v', 'libx264', '-preset', 'slow', '-crf', '17', '-maxrate', '28M', '-bufsize', '56M', '-profile:v', 'high',
  '-g', String(fps * 2), '-pix_fmt', 'yuv420p', '-tag:v', 'avc1', '-movflags', '+faststart', out,
], { stdio: 'inherit' });
if (ff.status !== 0) process.exit(1);
if (!process.env.KEEP_FRAMES) rmSync(dir, { recursive: true, force: true });
console.log(`Saved ${out}`);
