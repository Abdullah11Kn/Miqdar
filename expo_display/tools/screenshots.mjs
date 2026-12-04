// Draws chosen moments of the loop in Chrome and saves them as pictures, to check the display without watching it.
// Usage: node tools/screenshots.mjs <output folder> [seconds ...]   (default: one picture per key moment)
import { chromium } from 'playwright-core';
import { mkdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(dirname(fileURLToPath(import.meta.url)));
const out = resolve(process.argv[2] ?? join(here, 'dist', 'shots'));
const times = process.argv.slice(3).map(Number);
const list = times.length ? times : [3, 6, 10.5, 13, 16, 20, 25, 30.6, 34, 38, 41, 44.6, 46, 49, 55, 57, 60, 63, 66, 68.5, 71, 73.5, 77, 81.6, 84.6, 87.6, 93, 97, 99.8];
mkdirSync(out, { recursive: true });

export const CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const browser = await chromium.launch({ executablePath: CHROME, args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] });
const page = await browser.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: Number(process.env.DSF ?? 0.5) });
const errors = [];
page.on('pageerror', (e) => errors.push(e.stack || String(e)));
page.on('console', (m) => { if (m.type() === 'error' || m.type() === 'warning') errors.push(m.text()); });
await page.goto(pathToFileURL(join(here, 'dist', process.env.PAGE ?? 'Miqdar-Expo.html')).href + '?still=0' + (process.env.Q ? '&' + process.env.Q : ''));
try {
  await page.waitForFunction(() => document.body.dataset.ready === '1', null, { timeout: 60000 });
} catch (e) {
  console.error('The page did not finish loading.\n' + errors.join('\n'));
  await browser.close();
  process.exit(1);
}
for (const t of list) {
  await page.evaluate(([t, n]) => window.miqdar.draw(t, { samples: n }), [t, Number(process.env.SAMPLES ?? 1)]);
  await page.screenshot({ path: join(out, `t${String(t.toFixed(1)).padStart(5, '0')}.png`) });
}
await browser.close();
console.log(`${list.length} pictures in ${out}`);
if (errors.length) console.log('Console:\n' + [...new Set(errors)].join('\n'));
