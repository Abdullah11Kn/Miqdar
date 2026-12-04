// Renders the loop to an MP4, frame by frame, as a backup that plays in any video player or on a TV.
// The live page is sharper and smoother; use the video only if the page cannot run on the expo computer.
// Usage: node tools/render_video.mjs [fps=30] [width=1080] [page=Miqdar-Expo.html]
//   → dist/<page name>-<width>x<height>-<fps>fps.mp4
// Needs ffmpeg (brew install ffmpeg) and Google Chrome.
import { chromium } from 'playwright-core';
import { spawn } from 'node:child_process';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(dirname(fileURLToPath(import.meta.url)));
const fps = Number(process.argv[2] ?? 30);
const width = Number(process.argv[3] ?? 1080);
const height = Math.round((width * 1920) / 1080);
const pageName = process.argv[4] ?? 'Miqdar-Expo.html';
// Film quality: each frame averages this many renders (soft light, lens, motion blur). 1 draws as the live page does.
const samples = Number(process.env.SAMPLES ?? 32);
const first = Number(process.env.FROM ?? 0);
const count = process.env.FRAMES ? Number(process.env.FRAMES) : null;
const out = join(here, 'dist', `${pageName.replace('.html', '')}-${width}x${height}-${fps}fps.mp4`);

const browser = await chromium.launch({
  executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'],
});
const page = await browser.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: width / 1080 });
await page.goto(pathToFileURL(join(here, 'dist', pageName)).href + '?still=0');
await page.waitForFunction(() => document.body.dataset.ready === '1', null, { timeout: 60000 });
const loop = await page.evaluate(() => window.miqdar.LOOP);

const ff = spawn('ffmpeg', [
  '-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(fps), '-c:v', 'png', '-i', '-',
  '-c:v', 'libx264', '-preset', 'slow', '-crf', '16', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', out,
], { stdio: ['pipe', 'inherit', 'inherit'] });

const frames = count ?? Math.round(loop * fps) - first;
const started = Date.now();
for (let i = 0; i < frames; i++) {
  await page.evaluate(([t, n, f]) => window.miqdar.draw(t, { samples: n, fps: f }), [(first + i) / fps, samples, fps]);
  const png = await page.screenshot({ type: 'png' });
  if (!ff.stdin.write(png)) await new Promise((r) => ff.stdin.once('drain', r));
  if (i % (fps * 5) === 0) {
    const left = ((Date.now() - started) / (i + 1)) * (frames - i) / 1000;
    console.log(`frame ${i}/${frames}, about ${Math.round(left)} s left`);
  }
}
ff.stdin.end();
await new Promise((r) => ff.on('close', r));
await browser.close();
console.log(`Saved ${out}`);
