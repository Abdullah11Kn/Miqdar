// Builds dist/Miqdar-Expo.html: one file holding the page, the code, the photos and the Thmanyah fonts,
// so it opens from a USB stick on any computer with Chrome, with no internet and no server.
//
// The fonts are embedded only in this built file, which git ignores. Their licence allows embedding them in
// documents you create, and forbids hosting or uploading the font files: never put this file online.
import { build } from 'esbuild';
import { readFileSync, writeFileSync, mkdirSync, existsSync, statSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(dirname(fileURLToPath(import.meta.url)));
const fontsDir = join(here, '..', 'mobile', 'assets', 'fonts', 'thmanyah');
const FONTS = [
  ['Thmanyah Serif Display', 700, 'thmanyah-serif-display-Bold.otf'],
  ['Thmanyah Sans', 400, 'thmanyah-sans-Regular.otf'],
  ['Thmanyah Sans', 500, 'thmanyah-sans-Medium.otf'],
  ['Thmanyah Sans', 700, 'thmanyah-sans-Bold.otf'],
];

for (const [, , file] of FONTS) {
  if (!existsSync(join(fontsDir, file))) {
    console.error(`Missing ${file}. Run mobile/assets/fonts/install_thmanyah.sh first.`);
    process.exit(1);
  }
}
const fontCss = FONTS.map(([family, weight, file]) => {
  const b64 = readFileSync(join(fontsDir, file)).toString('base64');
  return `@font-face{font-family:'${family}';font-weight:${weight};font-style:normal;font-display:block;src:url(data:font/otf;base64,${b64}) format('opentype');}`;
}).join('\n');

const result = await build({
  entryPoints: [join(here, 'src', 'main.js')],
  bundle: true,
  format: 'esm',
  target: 'es2022',
  minify: !process.env.DEBUG_BUILD,
  loader: { '.jpg': 'dataurl', '.bin': 'dataurl', '.hdr': 'dataurl', '.gltf': 'text' },
  write: false,
  legalComments: 'none',
});
const js = result.outputFiles[0].text.replace(/<\/script/gi, '<\\/script');
const css = readFileSync(join(here, 'src', 'style.css'), 'utf8') + '\n' + readFileSync(join(here, 'src', 'film2', 'style2.css'), 'utf8');
const page = readFileSync(join(here, 'src', 'index.html'), 'utf8')
  .replace('/*FONTS*/', () => fontCss)
  .replace('/*STYLE*/', () => css)
  .replace('/*SCRIPT*/', () => js);

mkdirSync(join(here, 'dist'), { recursive: true });
// Three pages, the same code: film 1 (black), film 2 (white), and both one after the other.
const PAGES = [['Miqdar-Expo.html', '1'], ['Miqdar-Expo-2.html', '2'], ['Miqdar-Expo-Both.html', 'both']];
const batTemplate = readFileSync(join(here, 'tools', 'Start-Miqdar-Expo.bat'), 'utf8');
for (const [name, film] of PAGES) {
  const out = join(here, 'dist', name);
  writeFileSync(out, page.replace('/*FILM*/', film));
  // Each page gets its Windows launcher beside it, with Windows line endings.
  const batName = name.replace('Miqdar-Expo', 'Start-Miqdar-Expo').replace('.html', '.bat');
  writeFileSync(join(here, 'dist', batName), batTemplate.replaceAll('Miqdar-Expo.html', name).replace(/\r?\n/g, '\r\n'));
  console.log(`Built ${out} (${(statSync(out).size / 1e6).toFixed(1)} MB)`);
}
// The video player for the expo: the film-quality renders, both films one after the other. Needs the MP4s beside it
// (node tools/render_video.mjs).
const films = JSON.stringify(['Miqdar-Expo-1440x2560-30fps.mp4', 'Miqdar-Expo-2-1440x2560-30fps.mp4']);
writeFileSync(join(here, 'dist', 'Miqdar-Expo-Video.html'), readFileSync(join(here, 'tools', 'player.html'), 'utf8').replace('/*FILMS*/', films));
writeFileSync(join(here, 'dist', 'Start-Miqdar-Expo-Video.bat'), batTemplate.replaceAll('Miqdar-Expo.html', 'Miqdar-Expo-Video.html').replace(/\r?\n/g, '\r\n'));
console.log('Built the video player, Miqdar-Expo-Video.html');
