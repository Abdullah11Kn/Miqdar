# The expo display

Two product films that loop on a 27-inch monitor standing upright beside the scale, for people walking past.
Everything in them is 3D: the Miqdar scale itself, built from photos of the real one, the food (photo-scanned where a
scan exists), a real-proportion iPhone, and the logo. They do not copy the app's screens. The code is in `expo_display/`.

**For the expo, play the videos.** They are rendered at 60 frames a second and film quality: each frame is the average of 28 renders, which
gives soft shadows from large studio lights, a real lens's depth of field, motion blur and light captured from real
photo studios. The live pages draw the same films once per frame, so their light is harder; keep them as a backup.

- **Film 1** (100 s, black): the scale revealed, its parts, and a pomegranate weighed, seen and understood.
- **Film 2** (92 s, white): a banana and a biscuit, a plate built food by food, a phone linked from anywhere, and
  a day of reminders told by the arm's shadow.
- **Both**, one after the other (192 s): the switch from black to white catches the eye on its own. Use this at
  the expo unless one film is wanted.

## Running it at the expo

**From this Mac:** connect the monitor and turn it to portrait in System Settings → Displays (Rotation 90°).
Then run:

```bash
./expo_display/run_display.sh video    # the film-quality videos, both films (best)
./expo_display/run_display.sh both     # the live pages instead: both, or 2 for film 2 alone, or nothing for film 1
```

It opens the display in its own Chrome window and keeps the Mac and screens awake for 12 hours. Drag the
window to the upright monitor, then click it (or press F) for full screen.

**From another computer (a Windows PC, for example):** copy from `expo_display/dist/` to a USB stick
`Miqdar-Expo-Video.html`, `Start-Miqdar-Expo-Video.bat` and the two videos `Miqdar-Expo-1440x2560-60fps.mp4` and
`Miqdar-Expo-2-1440x2560-60fps.mp4`, all in one folder. For the live pages instead: `Miqdar-Expo-Both.html` with
`Start-Miqdar-Expo-Both.bat` (or `-2` for film 2, or no suffix for film 1). On the PC, put the monitor in portrait (Display settings → Orientation),
then double-click the `.bat`. It opens full screen in Chrome, or Edge if there is no Chrome. Or
open the `.html` file in Chrome and press F. It needs no internet and no installing. Set the PC never to turn
off the screen.

**If no browser can run:** the two MP4s play in any video player set to repeat, or from a USB stick on a TV.

Keys while it runs: Space pauses, ← and → move 2 s, 1 to 9 jump to an act (with both films, film 1's acts), D shows the time and frame rate,
F goes full screen. The mouse pointer is hidden over the display.

## Film 1: what it shows

| Seconds | Act |
|---|---|
| 0 to 8 | The logo in 3D rises out of the dark; the star falls into the bowl, which dips like a weighed plate. "Miqdar", مقدار, "ضعه على الميزان. صوّره. اعرف سعراته." / "Put it on the scale. See it. Know its calories." |
| 8 to 15 | The name as a dictionary entry: مِقْدار, miqdār, "the measure of a thing". "Every gram, counted." |
| 15 to 29 | The scale revealed by its rim lights, its touchscreen glowing first, then the whole of it turning. "The kitchen scale that sees what you eat." |
| 29 to 42 | X-ray: the shell turns to glass and the parts lift apart, named: Camera Module 3, load cell, HX711, Raspberry Pi 4, touchscreen. |
| 42 to 54 | 01 ضعه على الميزان / Put it on the scale: a pomegranate drops on the plate; the plate dips; 211 g counts up and settles, on the big number and on the scale's own screen; the camera flashes; the screen shows Analyzing, then the result. |
| 54 to 61 | 02 See it: the view from the scale's camera, straight down, with a viewfinder; a scan line, and the label رمّان / Pomegranate. |
| 61 to 76 | 03 اعرف سعراته / Know its calories: the rind turns to glass ("only the part you eat is counted"); the seeds pour out and form 88 kcal, then stack into carbs, sugar, protein and fat bars; "about 3 seconds from photo to result". |
| 76 to 89 | Gulf dishes in huge moving type; diabetes mode's warning before eating; Ramadan mode; the doctor's report. |
| 89 to 100 | The scale turning under the logo, the pomegranate's result on its screen. "جرّبه الآن", "Try it now. Put any food on the scale." Fade to black, and again. |

**The numbers are real.** The pomegranate's reading is the one the real scale showed on 2026-12-04 in Abdullah's
photos: 211 g, 88 kcal, carbs 20.1 g, protein 1.8 g, fat 1.3 g, sugar 14.8 g, a Gemini estimate. The seed bars
use those grams. "About 3 seconds" is what was measured on the iPhone (2.8 and 3.1 s). The diabetes bar is an
illustration of the warning; the 45 g limit is Miqdar's suggested per-meal carb number. The hardware names are
the real parts.

## Film 2: what it shows

| Seconds | Act |
|---|---|
| 0 to 8 | Out of black into a white room: a banana and a stack of orange-cream biscuits float. "أيّهما فيه سعراتٌ أكثر؟" / "Which one has more calories?" |
| 8 to 23 | The camera cranes down with the banana onto the scale: 185 g, the flash, Analyzing, 107 kcal. Then the biscuits: 34 g, 146 kcal. |
| 23 to 31 | To one side, coins drop into two columns, one coin for each 10 kcal in 100 g: 58 for the banana, 429 for the biscuit. "الحجم يخدع. الغرام لا." / "Size fools the eye. Grams don't." |
| 31 to 50 | A fruit plate built one food at a time from photo scans: an apple, a kiwi, then four lychees. Each time a green ring fills round the plate ("recorded after 5 seconds at rest") and the scale weighs only what was added. Done: one plate, three foods, one Gemini request. |
| 50 to 64 | The touchscreen shows Link a Phone with its code; a phone scans it and links; then the phone rises far away on a green line, the plate's weight still live on it. "Then use the scale from any network." |
| 64 to 80 | "يذكرك عندما تنسى" / "It reminds you when you forget a meal." From above, an hour dial round the scale; the sun goes round from 06:00 to 23:00 and the arm's shadow is the clock's hand. Breakfast logged; at 14:00 a reminder, because lunch is not logged; at 22:00 no reminder, because dinner is. |
| 80 to 92 | The logo in black and green over the turning scale. "جرّبه الآن", "Try it now. Put your food on the scale." Fade to black. |

**Its numbers.** The banana (185 g, 107 kcal, 2026-11-15) and the orange-flavoured biscuit (34 g, 146 kcal,
2026-11-05) are real readings from the real scale, analysed by Gemini. The banana's other values are not on record, so
its touchscreen shows only its calories. 58 and 429 kcal in 100 g are worked out from those readings (57.8 and 429.4),
and "more than 7 times" is their ratio (7.4). The plate's weights (180 g, +75 g, +60 g) are examples of how additions
are weighed, and it shows no calories. The reminder times are the app's (lunch 2 pm, dinner 10 pm, only if that meal
is not logged). The QR on the screens looks like one but holds no link, so a visitor's phone does nothing with it.

## How it is made

- `src/models.js`: the scale, to the proportions measured from Abdullah's photos of the real one (2026-12-04): the
  body from its side profile with a foot at each end and the sloped front with the touchscreen, the thin plate on a
  short post, the arm against the back wall bending forward to the camera, the switch and socket on the back, six
  vents low on each side near the back, the cable; what is inside it for the X-ray, the pomegranate (a rind
  painted in code, 388 seeds), and the logo extruded from the app's own vector paths (`tools/extract_logo.py`).
- `src/screen.js`: the scale's touchscreen, drawn the way `app.py` draws it, in the same colors and layout.
- `src/world.js`: the studio lights, the camera moves, the seeds' flights, everything placed from the time `t`.
- `src/overlay.js` and `src/style.css`: the type, in Thmanyah, with lines rising out of masks.
- Every shared moment is named in `K` in `src/anim.js`. To change a timing, change it there.
- Real assets in `assets/` (credits in `assets/CREDITS.md`, all CC0 from Poly Haven): the photo-scanned banana and
  pomegranate, and two photo-studio light captures. `src/assets.js` loads them; the build embeds them in each page.
- Film quality is `src/cinema.js`: each frame averages many renders, moving the time within a half-frame shutter
  (motion blur), the camera across a lens (depth of field, focused on what the shot is about), the lights across
  their size (soft shadows), and in film 2 a sky light round the room (soft shading under things). Each world's
  `renderFilm(t, n)` sets this up; `window.miqdar.draw(t, { samples: n })` uses it.
- Film 2's studio is a real floor that curves up into the wall (a cyclorama) in a neutral light grey, as white products
  are shot, so the ivory scale keeps its edges; lit by the studio capture and a large softbox, and partly self-lit
  (`paper` and `glow` in `world2.js`).
- Text comes in word by word, from soft focus to sharp (`block` in `src/overlay.js`), with no masks that clip letters.
- Film 2 is in `src/film2/`: `anim2.js` (its moments, `K2`, and its readings), `models2.js` (banana, biscuits, rice
  grain by grain, chicken, salad, coins, phone), `phone2.js` (the phone's screen), `world2.js`, `overlay2.js` and
  `style2.css`. It reuses the scale, its touchscreen and the logo from film 1.
- `src/main.js` plays one film or both; each built page says which (`dist/Miqdar-Expo.html`, `-2.html`, `-Both.html`),
  and `?film=1`, `2` or `both` overrides it.

Drawing cost on Abdullah's M1 Mac: film 1 about 6 to 10 ms a frame at 1440 × 2560 and 8 to 18 ms at 4K; film 2
about 4 to 10 ms at 1440 × 2560 and 8 to 17 ms at 4K, the most while the rice pours (60 frames a
second needs under 16.7 ms). A post-processing chain (bloom, film grain in the GPU) cost about 20 ms more, so the
vignette and grain are done in the page instead.

```bash
cd expo_display
npm install                                       # once: three.js, esbuild, playwright-core
node tools/build.mjs                              # builds the three pages in dist/ (needs the Thmanyah fonts installed)
node tools/screenshots.mjs <folder> 46 57 68.5    # pictures of chosen seconds of film 1, to check without watching
PAGE=Miqdar-Expo-2.html node tools/screenshots.mjs <folder> 12 44   # the same for film 2
SAMPLES=32 node tools/screenshots.mjs <folder> 46   # pictures in film quality
SAMPLES=28 node tools/render_video.mjs 60 1440                       # film 1's MP4, 60 fps film quality (about an hour;
                                                                     # frames go to dist/frames-*; run again to resume)
SAMPLES=28 node tools/render_video.mjs 60 1440 Miqdar-Expo-2.html    # film 2's
```

## Rules

- **Never upload `dist/`.** The built page embeds the Thmanyah fonts, which their licence allows in a document but
  not hosted online. Git ignores `dist/`. Do not publish it as a web page or share it beyond the expo computer.
- Only real or clearly illustrative numbers, as in the app. Do not add an accuracy figure until one is measured.
- If the scale's touchscreen design changes in `app.py`, change `src/screen.js` to match.
