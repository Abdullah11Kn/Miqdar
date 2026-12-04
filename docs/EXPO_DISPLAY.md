# The expo display

A 100-second product film that loops forever on a 27-inch monitor standing upright beside the scale, for people
walking past. Everything in it is drawn live in 3D: the Miqdar scale itself, built from photos of the real one, a
pomegranate, and the logo. It does not copy the app's screens. The code is in `expo_display/`.

## Running it at the expo

**From this Mac:** connect the monitor and turn it to portrait in System Settings → Displays (Rotation 90°).
Then run:

```bash
./expo_display/run_display.sh
```

It opens the display in its own Chrome window and keeps the Mac and screens awake for 12 hours. Drag the
window to the upright monitor, then click it (or press F) for full screen.

**From another computer (a Windows PC, for example):** copy `expo_display/dist/Miqdar-Expo.html` and
`Start-Miqdar-Expo.bat` (beside it) to a USB stick. On the PC, put the monitor in portrait (Display settings → Orientation),
then double-click `Start-Miqdar-Expo.bat`. It opens full screen in Chrome, or Edge if there is no Chrome. Or
open the `.html` file in Chrome and press F. It needs no internet and no installing. Set the PC never to turn
off the screen.

**If the page cannot run:** the same film as a video, `expo_display/dist/Miqdar-Expo-1080x1920-30fps.mp4`,
plays in any player set to repeat, or from a USB stick on a TV.

Keys while it runs: Space pauses, ← and → move 2 s, 1 to 9 jump to an act, D shows the time and frame rate,
F goes full screen. The mouse pointer is hidden over the display.

## What it shows

| Seconds | Act |
|---|---|
| 0 to 8 | The logo in 3D rises out of the dark; the star falls into the bowl, which dips like a weighed plate. "Miqdar", مقدار, "زِنه. صوّره. اعرفه." / "Weigh it. See it. Know it." |
| 8 to 15 | The name as a dictionary entry: مِقْدار, miqdār, "the measure of a thing". "Every gram, counted." |
| 15 to 29 | The scale revealed by its rim lights, its touchscreen glowing first, then the whole of it turning. "The kitchen scale that sees what you eat." |
| 29 to 42 | X-ray: the shell turns to glass and the parts lift apart, named: Camera Module 3, load cell, HX711, Raspberry Pi 4, touchscreen. |
| 42 to 54 | 01 Weigh it: a pomegranate drops on the plate; the plate dips; 211 g counts up and settles, on the big number and on the scale's own screen; the camera flashes; the screen shows Analyzing, then the result. |
| 54 to 61 | 02 See it: the view from the scale's camera, straight down, with a viewfinder; a scan line, and the label رمّان / Pomegranate. |
| 61 to 76 | 03 Know it: the rind turns to glass ("only the part you eat is counted"); the seeds pour out and form 88 kcal, then stack into carbs, sugar, protein and fat bars; "about 3 seconds from photo to result". |
| 76 to 89 | Gulf dishes in huge moving type; diabetes mode's warning before eating; Ramadan mode; the doctor's report. |
| 89 to 100 | The scale turning under the logo, the pomegranate's result on its screen. "جرّبه الآن", "Try it now. Put any food on the scale." Fade to black, and again. |

**The numbers are real.** The pomegranate's reading is the one the real scale showed on 2026-12-04 in Abdullah's
photos: 211 g, 88 kcal, carbs 20.1 g, protein 1.8 g, fat 1.3 g, sugar 14.8 g, a Gemini estimate. The seed bars
use those grams. "About 3 seconds" is what was measured on the iPhone (2.8 and 3.1 s). The diabetes bar is an
illustration of the warning; the 45 g limit is Miqdar's suggested per-meal carb number. The hardware names are
the real parts.

## How it is made

- `src/models.js`: the scale (body extruded from its side profile, the sloped front with the touchscreen, the
  round plate, the camera arm, the vents, the cable), what is inside it for the X-ray, the pomegranate (a rind
  painted in code, 388 seeds), and the logo extruded from the app's own vector paths (`tools/extract_logo.py`).
- `src/screen.js`: the scale's touchscreen, drawn the way `app.py` draws it, in the same colors and layout.
- `src/world.js`: the studio lights, the camera moves, the seeds' flights, everything placed from the time `t`.
- `src/overlay.js` and `src/style.css`: the type, in Thmanyah, with lines rising out of masks.
- Every shared moment is named in `K` in `src/anim.js`. To change a timing, change it there.

Drawing cost on Abdullah's M1 Mac: about 6 to 10 ms a frame at 1440 × 2560 and 8 to 18 ms at 4K (60 frames a
second needs under 16.7 ms). A post-processing chain (bloom, film grain in the GPU) cost about 20 ms more, so the
vignette and grain are done in the page instead.

```bash
cd expo_display
npm install                                       # once: three.js, esbuild, playwright-core
node tools/build.mjs                              # builds dist/Miqdar-Expo.html (needs the Thmanyah fonts installed)
node tools/screenshots.mjs <folder> 46 57 68.5    # pictures of chosen seconds, to check without watching
node tools/render_video.mjs 30 1080               # the MP4 (about 15 minutes; 60 1440 for a sharper, longer one)
```

## Rules

- **Never upload `dist/`.** The built page embeds the Thmanyah fonts, which their licence allows in a document but
  not hosted online. Git ignores `dist/`. Do not publish it as a web page or share it beyond the expo computer.
- Only real or clearly illustrative numbers, as in the app. Do not add an accuracy figure until one is measured.
- If the scale's touchscreen design changes in `app.py`, change `src/screen.js` to match.
