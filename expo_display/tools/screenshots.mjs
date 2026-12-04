// Draws chosen moments of the loop in Chrome and saves them as pictures, to check the display without watching it.
// Usage: node tools/screenshots.mjs <output folder> [seconds ...]   (default: one picture per key moment)
import { chromium } from 'playwright-core';
import { mkdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(dirname(fileURLToPath(import.meta.url)));
const out = resolve(process.argv[2] ?? join(here, 'dist', 'shots'));
const times = process.argv.slice(3).map(Number);
const list = times.length ? times : [2.8, 6.5, 12.8, 16.5, 19.4, 22.2, 24.1, 26.5, 29.8, 31.0, 35.4, 37.5, 42.6, 46.0, 47.9, 51.8, 55.0, 60.6, 64.6, 68.6, 74.5];
mkdirSync(out, { recursive: true });

export const CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const browser = await chromium.launch({ executablePath: CHROME, args: ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] });
const page = await browser.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: 0.5 });
const errors = [];
page.on('pageerror', (e) => errors.push(e.stack || String(e)));
page.on('console', (m) => { if (m.type() === 'error' || m.type() === 'warning') errors.push(m.text()); });
await page.goto(pathToFileURL(join(here, 'dist', 'Miqdar-Expo.html')).href + '?still=0');
try {
  await page.waitForFunction(() => document.body.dataset.ready === '1', null, { timeout: 60000 });
} catch (e) {
  console.error('The page did not finish loading.\n' + errors.join('\n'));
  await browser.close();
  process.exit(1);
}
for (const t of list) {
  await page.evaluate((t) => window.miqdar.draw(t), t);
  await page.screenshot({ path: join(out, `t${String(t.toFixed(1)).padStart(5, '0')}.png`) });
}
await browser.close();
console.log(`${list.length} pictures in ${out}`);
if (errors.length) console.log('Console:\n' + [...new Set(errors)].join('\n'));
