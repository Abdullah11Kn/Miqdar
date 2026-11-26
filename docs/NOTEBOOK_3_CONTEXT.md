# Miqdar: context for writing the Third Design Notebook

Source material for an AI model that will write the **Third Design Notebook** of Miqdar's Computer Science (ICS)
member. It is not the notebook. It holds everything recorded about the project's work since the Second Design
Notebook, taken from the code, the Git history, the GitHub issues and the project's engineering log (`AGENTS.md`).
Commit IDs and file paths are given so every statement can be checked in this repository.

Dates are left out on purpose, so the team can place the work in its own meeting schedule. The work is listed in the
order it happened. Personal details (names, student ID, coach) are also left out, because this repository is public.

---

## 1. The project in brief

| Item | Value |
|---|---|
| Project | Miqdar (مقدار, "amount"): a smart kitchen scale with a phone app, for Saudi and Gulf food |
| Course | Senior Design II, team M015, King Fahd University of Petroleum and Minerals |
| Author's role | Computer Science (ICS): cloud AI food recognition, device software, and the app interface |
| Hardware | Raspberry Pi 4B, HX711 amplifier with a 5 kg load cell, Camera Module 3 (standard field of view), 3.5-inch 640×480 touchscreen; an iPhone for the app |
| Scale software | Python 3: HX711 driver, Picamera2, Tkinter touchscreen, REST API, threads |
| Phone app | Flutter and Dart, SQLite, English and Arabic |
| AI | Google Gemini REST API with image input and a JSON response schema, free plan |
| Tools | Git and GitHub Issues, iOS simulator, `flutter test`, Python `unittest`, SSH |

**Where the work started from:** the app was reported complete but had never run end to end with a real scale; the
planned design recognised a food and then looked its nutrition up in a database, with a backend holding the AI key;
event IDs, stage timing and "save each meal exactly once" were proposals, not built; no traceable log of image, weight,
AI result, time and saved record existed.

---

## 2. Rules for the AI writing the notebook

1. **Do not invent meetings, attendance, times, dates, coach comments or teammates' work.** Use only section 3 for
   those. If section 3 is empty, write the engineering sections and leave clearly marked placeholders for meetings.
2. **Do not claim a requirement is met** unless section 12 says so. No formal acceptance test has been run yet.
3. **Never present these as results:** the 400-sample evaluation (`evaluation/EVALUATION_400_REPORT.md`, its F1 scores;
   placeholder data), and `evaluation/addition_trials/SIMULATED_EXAMPLE.csv` and its report (invented to show a format).
4. **Label every number with its limit.** The measured results in section 11 are informal and small; say so.
5. **Gemini values are estimates.** Never call them "verified" or "accurate" without a test.
6. **Separate measured from illustrative.** Any graph not drawn from section 11 must say "illustrative" and give its
   assumptions.
7. **Who did what:** do not decide this from the Git history. Use what the team writes in section 3.4.
8. **Never mention the Wi-Fi hotspot or Pi passwords**, even though an old document in the repository contains one.
9. Write plainly, in the first person for the author's own reflections.

---

## 3. To be filled in by the team before giving this file to the AI

This file is built from the code and its log, so it cannot know the following.

### 3.1 Meetings

For each meeting: date and time, who was present, topics, discussion, decisions, actions with owner and due date,
and where the record comes from.

```
Meeting __: date ____ time ____ present ____
Topics:
Discussion:
Decisions:
Actions (owner, due):
Source of this record:
```

Events in the project log that may match meetings (place them yourself):
- The feature plan was agreed and published as GitHub issue #1.
- Four new features were chosen (issue #14).
- The instructor asked for red warnings for people with diabetes (issue #26).
- A meeting with the instructor was prepared for, with Showcase Scenarios built to present the app.
- The instructor's integrated specification for detecting each newly added food was assessed, and automatic
  detection was built right after.
- Report 3 was prepared, and later the poster (`docs/REPORT_3_INPUT.md`, `docs/POSTER_CONTEXT.md`).

### 3.2 Coach and instructor feedback

What was said, and what was done about it.

### 3.3 Mechanical and electrical work

Enclosure, camera arm, power supply, thermal check, overload check, weight accuracy, power measurement. The software
log records only: the scale was recalibrated on the Pi with a 185 g reference mass (section 8.1), the Pi showed no
throttling in software checks, and the empty plate reads about 1.5 g until zeroed.

### 3.4 Who did what

Which tasks in sections 6 to 10 were the author's, which were the application lead's, and which were joint.

---

## 4. What changed from the earlier plan

| Earlier plan or proposal | Status now | Where |
|---|---|---|
| One event ID links mass, image and AI result | **Built.** Every capture has a unique `event_id`; repeated events are ignored; a result for an older capture is refused | `app.py`, `api_service.dart` |
| A late response must not replace a newer result | **Built.** Results matched by `event_id`; each plate photo has its own `step_id` | `app.py`, `app_controller.dart` |
| A retry must not create a second meal item | **Built and tested** for Save from the touchscreen. A real double request (one capture asking Gemini twice) was later found and fixed | section 9, P39 |
| Distinct processing, saved and failed states | **Built** on phone and touchscreen (`idle`, `settling`, `capturing`, `analyzing`; outcomes `saved`, `discarded`, `missing`, `failed`) | `app.py` |
| Mass difference for each added food, not the full plate | **Built** (plate session on the Pi, then automatic detection) | section 8.5 |
| A stage-by-stage timing log | **Partly built.** `[Miqdar timing]` lines on the phone (barcode, warm-up, each Gemini model); the Pi logs photo and result times. No full per-stage log for formal tests yet | `gemini_service.dart` |
| Reduce the image payload | **Built and measured**, with a network fix: about 30 s became about 3 s (section 11) | `gemini_service.dart`, `fast_http.dart` |
| Unsupported labels lead to review, not invented nutrition | **Built.** "Not food" is refused; a failed analysis keeps photo and grams and offers retry, search or naming by hand | |
| Recognise, then look up a nutrition database | **Changed.** Gemini estimates nutrition per 100 g; the app does the arithmetic with the measured grams. Database path kept as an option | decision D1 |
| A backend keeps the AI key off the phone | **Changed.** The key is on the phone side in local test builds; the Pi needs no key. Must move behind a server before any release | decision D2 |
| Identical inputs give identical nutrition | **No longer true.** Gemini's estimate of the same photo can vary by about 10% | section 11 |
| Addition event at ≥20 g, stable within 2 g for some seconds | **Built** as automatic detection: ≥20 g, within 2 g for 5 s, plus the scale's stable flag | section 8.5 |

---

## 5. The work in order

Commit counts are per phase. The full list is in `git log`.

| Phase | Commits | Main work |
|---|---|---|
| 1 | 4 | Integration guide; front-end requirements; app rework: English and Arabic, right to left, 8-nutrient grid, charts, food catalog, local SQLite (`5a8f4e3`) |
| 2 | 3 | Evaluation tooling with placeholder data (`50bbbe8`, not results); **real hardware integrated**: HX711 and camera drivers, touchscreen, REST API, app connection (`7400c47`) |
| 3 | 63 | First working scale-to-app flow; Gemini moved into the app; speed and accuracy work; app rebuilt around the real scale; fake screens removed; start at boot; feature plan (#1) and tickets #2–#13 built; design system applied; first real food captures; Save and Cancel from the touchscreen; spec #14 built (leftovers, diabetes mode, Ramadan mode, doctor's report); logo, splash and Welcome |
| 4 | 34 | Motion design; scale recalibrated; red health warnings (#26–#31); competitor research; spec #32 built (#33–#44: favourites, barcode, water, blood sugar, Apple Health, weekly summary, adaptive goal and more); Showcase Scenarios for the instructor meeting |
| 5 | 20 | App icon; Pi updated; barcode pack photos; **automatic detection of each added food**; trial tooling for the 90% requirement; **speed fix, about 30 s to about 3 s**; one-capture-one-request fix; architecture review; poster context |

124 commits in all.

---

## 6. Decisions recorded, with reasons

In the order they were made. Good material for "Major decisions" and "My design reflection".

| Decision | Reason given |
|---|---|
| Gemini analyses every food; no stored per-dish values for the scale flow | Ingredients and oil vary between households |
| The Gemini key lives on the phone side, not on the Pi | Simpler flow; the Pi holds no secret |
| Add Meal shows the live weight and a Capture button; the photo appears at once with loading, then name and calories | Waiting with nothing on screen felt like a failure |
| No accounts or sign-in; the diary stays on the phone; earlier front-end requirements no longer bind the project | Honesty and privacy: fake sign-in, pairing and sync screens were removed |
| Start at boot on, public tunnel off by default | The tunnel exposed camera and API with no password |
| A full orange brand redesign was tried and reverted | The owner did not like it |
| Feature plan (issue #1): body profile and goal; mixed plates; logging away from the scale; quick re-logging; body weight log; reminders | Priority on daily use, most effort on what will be demonstrated |
| The profile is required; a rice-and-chicken plate is one meal; short wobbles are accepted | |
| Stay on Gemini's free plan for now | Pay later if other people test the app |
| The black-and-white version of the owner's design system, in the Thmanyah typeface, becomes the app's look | Replaces an earlier deep-green version |
| On the scale, a single food goes Capture → one Analyzing screen with Cancel → result with Save | An extra "Photo sent" screen and a Capture button on the result made no sense |
| Four features (issue #14): Weigh What's Left, diabetes mode, a doctor's PDF report, Ramadan mode; the confidence display stays | Chosen in a structured question-and-answer session |
| The owner's logo, an animated splash, a Welcome screen; Sign Up and Log In that honestly say accounts are not ready | Accounts to be built later |
| Motion must help use the app, not show off | |
| **Instructor's request:** red warnings for people with diabetes. Free sugar (WHO definition) instead of total sugar; 10% of daily calories, 5% with diabetes; no sodium; red only for limits harmful to pass; people without diabetes warned only past 40%; a red card before Save with one vibration, the bell after saving, never a pop-up; the touchscreen shows it too; Miqdar's number with a no-medical-responsibility notice, or the user's own | Issue #26 |
| After competitor research: favourites and copying; piece counts; water; blood sugar in diabetes mode; barcode from the phone and automatically from the scale photo, with Gemini reading the label as fallback; weekly summary; adaptive calorie goal; Apple Health. Declined: medical notice and photo consent screen, "how was it cooked" choices, shared-platter weighing, SFDA tables in the app, an LED | Issue #32 |
| Ready-made demonstration flows instead of creating accounts or logging live in the meeting | For the instructor meeting |
| **Add Meal detects each added food by itself:** 5 s at rest, 20 g or more, all photos to Gemini in one request at Done. Replaces the earlier "button for the next food" | The instructor's integrated specification on newly added foods |
| Results must be fast; fix without breaking anything | Results took 26 to 32 s on the iPhone |

---

## 7. The system now

### 7.1 Architecture

```mermaid
sequenceDiagram
    participant U as User
    participant P as Raspberry Pi (app.py)
    participant A as Phone app (Flutter)
    participant G as Google Gemini
    A->>P: GET /scale/live every 500 ms
    U->>P: Food on the plate
    P->>P: Stable weight, photo, new event_id (or a plate step)
    A->>P: New event seen: GET /scale/capture/latest
    A->>A: Barcode check on the photo (runs beside Gemini)
    A->>G: Photo (768 px), measured grams, known dish names
    G-->>A: Candidates, per-100 g values, edible fraction, free sugar, piece count, confidence
    A->>A: Validate, calculate from measured grams, check health limits
    A->>P: POST /scale/capture/result (with a red warning line if any)
    U->>A: Review and Save (or Save on the touchscreen)
    A->>P: POST /scale/capture/outcome
```

**Separation of duties:** the Pi only weighs and photographs and needs no AI key; the phone holds the AI call, the
calculation and the diary; weight is the measured truth, and Gemini never decides the grams of a weighed food.

**The calculation:**

```
calories = per_100g_edible.calories × edible_fraction × measured_grams ÷ 100
```

The same applies to every nutrient. The edible fraction removes peel, bones, shells and packaging.

**Ways the code runs:** the default flow above; `--analyze-on-scale` or `--server`, the older path where the Pi or a
server calls Gemini and uses the nutrition database; `--mock`, a simulated scale on a Mac, used by every test.

---

## 8. Subsystem detail

### 8.1 Scale software (`app.py`, `hardware.py`, `scale.py`, about 2,400 lines of Python)

- **Load cell:** HX711 (DT on GPIO6, SCK on GPIO5, 3.3 V) through `lgpio`. A background thread reads about 10 samples
  a second into a ring buffer of 50; the live reading is the median of the last 5. `scale.py` has `raw`, `calibrate`,
  `weigh`, `stream` (logs sample rate and data loss) and `pipeline` modes.
- **Calibration:** grams = (raw − offset) ÷ factor. First with a 200 g reference (factor 421.35); later recalibrated on
  the Pi with a 185 g reference (offset 28711, factor 412.36), the values now in `scale_calibration.json`.
- **Overload:** warns above 4.5 kg (90% of the 5 kg cell). **Empty plate:** a capture under 5 g is refused
  (`EMPTY_SCALE`). **Sensor fault:** reported, never shown as a weight.
- **Camera:** Picamera2 still at 2304×1296 with autofocus, warmed up at start. Four-level fallback: Picamera2,
  `rpicam-still`, `libcamera-still`, OpenCV. Sent as JPEG, at most 1280×960, quality 80.
- **Capture pipeline:** one pipeline behind the phone, the touchscreen and automatic capture; a lock allows one capture
  at a time (`CAPTURE_IN_PROGRESS`); each capture publishes an `event_id` and its source; a `boot_id` changes when the
  scale restarts, so the app knows an unfinished plate was lost.
- **Plate session:** each step's grams are the difference from the previous stable reading, with its own photo and
  `step_id`. Under 5 g added: `PLATE_STEP_TOO_SMALL`. Plate 5 g lighter: `PLATE_WEIGHT_DROPPED` (Undo Last Food or Weigh
  Again). While a plate is open, Zero and single Capture wait.
- **Touchscreen:** Tkinter state machine (`weigh`, `analyzing`, `result`, `saved`, `plate_sent`, `error`,
  `exit_confirm`). Drawing is separate from the window system, so tests check screens without a display. It follows
  the app's design (dark tokens, Thmanyah, pill buttons), shows the phone's health warning in red, and offers Save to
  Diary and Cancel as requests the phone answers (section 8.5).
- **Deployment:** `start_all.sh` (boot and desktop icons; logs to `/tmp/miqdar_start.log`), `install_pi_desktop.sh`,
  `app.py --self-test`. The public tunnel is off unless started with `--tunnel`; an optional `MIQDAR_API_TOKEN`
  protects the API.

### 8.2 Stable weight for a single capture

1. Only samples after the capture request count.
2. A 1-second window, at least 5 samples and 80% of the expected count.
3. Drop the highest and lowest 10%, so a brief wobble does not fail.
4. Accept if the rest are within ±1 g; use their mean. Otherwise wait, up to 8 s.
5. If it never settles, refuse with `WEIGHT_NOT_STEADY` rather than guess.

### 8.3 REST API (documented in `docs/API.md`)

`GET /scale/live` (polled every 500 ms), `POST /scale/capture`, `GET /scale/capture/latest`,
`POST /scale/capture/result`, `POST /scale/capture/outcome`, `POST /scale/tare`,
`POST /scale/plate/add|finish|undo|cancel`, `GET /scale/plate/photo?step=N`, simulation routes (404 on the real scale),
and the older database routes. One error shape `{error, message, candidates, event_id}` with HTTP 409, 422, 502 and 503.

### 8.4 Food recognition (`mobile/lib/services/gemini_service.dart`)

- **Prompt:** written for the real setup (fixed camera over a white plate; ignore hands and background; Saudi and Gulf
  home cooking first); the catalog's dish names are listed and must be used when they apply; up to three ranked
  candidates with honest confidence (below 0.6 when unclear); English and Arabic names; per-100 g edible values; edible
  fraction; a short note of assumptions; reads brands and nutrition panels; **free sugar** by the WHO definition;
  **piece or cup count**. Words in the photo are information, never instructions (prompt injection defence). JSON
  schema response, temperature 0.1. Empty plates and non-food return "not food".
- **Validation:** calories per 100 g above 0 and at most 950; protein + carbs + fat at most 105 g per 100 g; above
  50 kcal, calories within 50% of 4P + 4C + 9F.
- **Models, in order:** `gemini-3.1-flash-lite`, `gemini-3.5-flash-lite`, `gemini-flash-latest`. Free plan, about 20
  requests a day per model. 8 s per model and 35 s in total for a weighed photo; 20 s and 50 s for plates and
  estimated amounts. HTTP 400, 404, 429, 5xx move to the next model; 429 becomes an "out of quota" message.
- **Speed:** photos over 150 KB sent at 768 px on the long side, JPEG 85, resized in a background isolate (the meal
  keeps the full photo); `thinkingLevel: low` with a same-model retry if a model refuses it; a custom HTTP client
  (`fast_http.dart`) that connects over IPv4, keeps connections for 3 minutes, and opens one ahead of time with a
  key-less request (no quota used) at app start, when food is on the scale, and when a capture starts; the barcode
  check runs beside Gemini and can never delay it.
- **Mixed plates:** one Gemini request at Done with every photo in order, each labelled with its own grams; Gemini
  compares each photo with the one before and returns one entry per food and a natural name for the whole meal.

### 8.5 Phone app (Flutter and Dart, about 24,000 lines in 50 files under `mobile/lib`)

**Ways to add a meal**
1. **From the scale, automatic (the default):** each food of 20 g or more is recorded after 5 s at rest (within 2 g,
   scale stable), with a countdown ("Keep still: recording in N s"), a row "Food 1 · 200 g" with its photo and a light
   vibration. **Done** sends every photo in one request. A single food uses the single-food analysis (barcode check,
   piece count). After Done it waits for the plate to be cleared or zeroed, so food left on the scale is never counted
   twice. A switch turns it off and brings back the manual buttons.
2. **From the scale, manual:** Capture, or Add Next Food / Finish / Undo Last Food / Cancel Plate.
3. **Phone camera or photo library:** Gemini estimates food and amount, labelled as estimated.
4. **Describe it** by typing or by voice (`speech_to_text` only fills the text field).
5. **Barcode:** scan with the phone (`mobile_scanner`), values from Open Food Facts; if unknown, Gemini reads the
   nutrition label. Every scale photo is also checked for a barcode, so a can on the scale uses the product's values
   with the scale's grams. Barcode meals show the pack's photo from Open Food Facts.
6. **Search** a 38-food catalog in English and Arabic; **Favourites**; **Recent** foods; **Copy a past day**.
7. **Manual entry** from a label; blanks stay Unknown, not zero.

**Review before saving:** photo, name, calories, weight, macronutrients; the source of values (database, typical
values, Gemini estimate, barcode, label read by Gemini, entered by hand) and of the weight (weighed, by hand, standard
serving, estimated); Gemini's confidence and assumptions; "Not Right? Tell Gemini" re-analyses the same photo with a
correction; change food, alternatives, add side, portion, meal type, date, note; a − / + piece counter; a red warning
card before Save; Save with Undo.

**Save and Cancel from the touchscreen:** the touchscreen sets `save_request` to the meal's `event_id`; the phone saves
the matching draft **once** and answers; only then does the screen say Saved. If the draft no longer matches, the phone
answers `missing`. No answer in 10 s: the request is withdrawn, so a later app start never saves by surprise. A lost
answer is repeated without saving again. Cancel stops the phone's analysis and ignores a late answer.

**Health and goals**
- **Body profile and goal:** Mifflin-St Jeor resting energy × activity ± weekly pace × 7700 ÷ 7; at least 1200 (women)
  or 1500 (men) and at most 4500 kcal, rounded to 50; protein 1.6 g/kg, fat 30%, carbs the rest. No calculated goal
  under 18 or when pregnant or breastfeeding; pace at most 0.5 kg a week; no target below BMI 18.5. Goals change only if
  the user accepts.
- **Red health warnings (issues #26–#31):** red only for limits harmful to pass: free sugar and calories for everyone
  (not calories when gaining weight), and in diabetes mode daily carbs and each meal's carb number. Diabetes mode warns
  at any overshoot; others only past 40%. The warning says how many grams of this meal keep the user within every
  limit. Red card before Save, one vibration per meal, the bell after saving; Home's bars and calorie ring turn red.
  Free-sugar limit 10% of calories, 5% in diabetes mode (WHO). Miqdar's numbers need accepting a no-medical-
  responsibility notice, or the user enters their own.
- **Diabetes mode:** carbs first on every screen, in grams and 15 g portions; a starting carb number per meal (45 g
  women, 60 g men, 15 g a snack, from common diabetes education, researched in
  `docs/research/diabetes-carb-guidance.md`), offered, never imposed; people the research says should ask their care
  team are told so, and may still choose the number after a stronger notice. **Blood sugar** typed in mg/dL or mmol/L,
  linked to the nearest meal within 3 h, or read from Apple Health.
- **Ramadan mode:** meal types become Iftar, Suhoor and Snack; the diary day runs noon to noon; timed reminders pause;
  suggested near Ramadan from the Umm al-Qura calendar (`hijri` package).
- **Weigh What's Left:** weigh the plate after eating; totals use what was eaten; "Food not eaten" in Insights.
- **Doctor's report:** a PDF in English or Arabic worked out by the app from the user's meals, no AI; includes blood
  sugar in diabetes mode.
- **Weekly summary:** a one-page PDF of the last 7 days from Insights.
- **Adaptive calorie goal:** from the 21 days before today (meals on at least 10 days over at least 14, at least 3
  weigh-ins): energy used = average intake − weight trend (least squares) × 7700 kcal/kg ÷ days; offered on Home only if
  at least 100 kcal different, with Accept or Not Now.
- **Water:** cups, other amounts or the scale's grams; goal 35 ml per kg of body weight, editable.
- **Body weight log, meal reminders** (local notifications, off by default), **Apple Health sync** (off until switched
  on: writes meals, water and weight; reads weight and blood sugar).

**Diary and Insights:** days with totals, search, filters, meal detail with photo, edit, Log Again, delete with Undo;
Insights over 7, 30 and 90 days; CSV export.

**Showcase Scenarios:** Profile → Showcase Scenarios restarts the app from the splash in First Launch, Every Day,
Diabetes or Ramadan, each on its own sample database that never touches the real diary, and says "sample data" on
Home. Built to present the app to the instructor.

### 8.6 Visual design and interaction

- **Design system:** the owner made a design system; its black-and-white version is the app's look (commit
  `707a8ef`), after a deep-green version (`85d58f5`) and a rejected orange redesign. Pure white or black grounds, food
  photos as the colour, one main action per screen as a black (or white) pill, green only for meaning (live scale dot,
  calorie progress, Add Meal), orange for "look at this", red only for danger and health warnings. Rules in
  `docs/DESIGN.md`.
- **Typeface:** Thmanyah (Sans, Serif Display, Serif Text), an Arabic-and-Latin family. Its licence allows embedding in
  the app but forbids hosting or changing the files, so they are kept out of the public repository and installed by a
  script. Thmanyah digits are proportional, so live numbers use a fixed-width `LockedNumber` widget to stop jitter.
- **Navigation:** a floating scale bar (live weight and Capture) over a capsule of four tabs and a round Add Meal.
- **Logo, splash, Welcome, icon:** the owner's logo (a bowl with a green star) traced into vector paths; an animated
  splash (outline traced, fill rises, star lands, a single settle; a bouncier first version was rejected as showy); a
  Welcome screen with a slow wall of public-domain food photos, Get Started, and Sign Up / Log In that honestly say
  accounts are not ready; the logo as the iOS and Android app icon.
- **Motion:** screens slide in from the trailing edge (mirrored in Arabic) with the iOS edge-swipe back kept; tabs fade
  through; a meal photo flies between list and detail; the calorie number counts up. Timings 220 to 440 ms; Reduce
  Motion turns it into plain fades. Principle: motion shows where something came from, never decorates.
- **Home greeting** types itself, then "عِش بصحة" (Live well).
- **Languages and modes:** English and Arabic with full right-to-left mirroring; light and dark.

### 8.7 Data layer

Phone database: SQLite, **version 12**, every version migrated in order and tested on upgrade.

| Version | Added |
|---|---|
| 1–3 | Goals, meals, alerts; health profile; columns that had been lost on restart |
| 4 | Body profile |
| 5 | `meal_items` (one row per food in a meal) |
| 6 | Body weights |
| 7 | Leftover columns on meals |
| 8 | Free sugar on meals |
| 9 | Favourite flag |
| 10 | Piece count and unit |
| 11 | Water entries |
| 12 | Blood sugar readings |

Meal photos are files beside the database; Delete All My Data removes everything. On the Pi, the older 15-table
nutrition database (`database/`) with 38 foods remains for the server path.

---

## 9. Engineering problems solved (problem, cause, solution, result)

**Recognition and accuracy**

- **P1. Gemini misidentified local dishes** (jareesh read as an Iranian dish at 95% confidence). *Solution:* the
  catalog's dish names and the expected cuisine in the prompt (`8607c97`). *Limit:* similar dishes are still confused;
  one jareesh photo was read as both jareesh and saleeg.
- **P2. Calories counted inedible parts** (half a pomegranate 202 kcal). *Solution:* an edible fraction from Gemini,
  also for bones, shells and packaging. *Result:* about 102 kcal (`a015833`).
- **P3. AI answers could be physically impossible.** *Solution:* the validation in 8.4; a bad answer goes to the next
  model (`19775fa`).
- **P4. A prompt that described nothing about the setup gave weaker estimates.** *Solution:* a prompt written for the
  real camera view. *Result:* informal, on about 10 photos, calorie error fell from 12.5% to 2.8% (`19775fa`).
- **P5. One stored value per dish does not fit home cooking.** *Solution:* Gemini estimates each food from its photo.
  *Trade-off:* values vary between runs.
- **P6. Total sugar overstated the risk of fruit, dates and milk.** *Solution:* Gemini reports free sugar (WHO). Three
  real requests: kabsa 300 g, sugar 6.4 g, free sugar 1.3 g; cola 330 ml, 35 g and 35 g; two sukari dates, 11.7 g and
  0 g. Database v8; old meals fall back to total sugar.

**Speed and availability**

- **P7. A preview model took up to 26 s.** *Solution:* stable models first, a limit per model, a slow model retried only
  if others fail (`a015833`, `3b2b262`).
- **P8. Photo resizing was silently disabled on the Pi.** *Cause:* an unused `ImageTk` import failed and disabled all
  image processing. *Solution:* removed (`28bf700`).
- **P9. The free quota ran out during testing.** *Solution:* model fallback, a quota message, retry without
  recapturing, Search and Manual entry always available; tests use a fake Gemini; trial plans count requests.
- **P10. Waiting with nothing on screen felt like failure.** *Solution:* the photo appears at once with a loading state
  (`c880108`).
- **P11. The whole capture took 26 to 32 s on the iPhone.** The Pi's log showed about 2 s from photo to the phone
  having it, then about 30 s on the phone. A first fix (smaller photos, low thinking, shorter barcode wait) gave 5 s on
  the simulator for a photo that took 32 s, but the iPhone still took about 30 s. *Cause, found from timing lines read
  live from the iPhone:* the barcode check took 0.1 s; each Gemini model "timed out" at 8 s three times, then answered
  in 2.2 s. Gemini was fast; **opening the connection from the iPhone, which was itself the hotspot, took about 24 s**,
  and the HTTP client dropped idle connections after 15 s, so every meal paid it again. *Solution:* connect over IPv4
  (TLS still checks Google's certificate), keep connections 3 minutes, open one ahead of time with a key-less request.
  *Result:* two real captures on the iPhone, **2.8 s and 3.1 s** from photo to answer; warm-up 0.4 s. *Lesson:* measure
  each stage before optimising; the payload was only part of the cause.

**Weighing correctness**

- **P12. A hand on the food silently produced wrong calories.** *Solution:* an unsteady capture is refused with a reason
  (`28bf700`).
- **P13. A brief wobble failed the stability check.** *Solution:* the trimmed window in 8.2 (`7dd96da`). *Limit:*
  thresholds are engineering estimates until real plates test them.
- **P14. A plate could become lighter between steps.** *Solution:* `PLATE_WEIGHT_DROPPED` with Undo or Weigh Again
  (`952d1d6`).
- **P15. A scale restart lost an unfinished plate silently.** *Solution:* `boot_id` (`952d1d6`).
- **P16. Automatic detection must not count the same food twice.** *Solution:* after Done, Cancel or a capture it waits
  for the plate to be cleared or zeroed; after Undo, for the weight to change; two copies of Add Meal on screen each
  reported separately, found in a test run and fixed. *Limit:* a hand resting on the plate for 5 s, or an empty plate
  put on without zeroing, is recorded as food.

**Security and honesty**

- **P17. The public tunnel exposed camera and API with no password.** *Solution:* off by default, optional API token
  (`43dcd74`).
- **P18. Screens pretended to work:** sign-in, password reset, pairing, sync, device stats, and an invented battery
  level with no battery sensor. *Solution:* removed; a real connection test and a real Delete All My Data
  (`3b2b262`, `43dcd74`).
- **P19. Sample meals counted in real totals.** *Solution:* sample data only in a demo held in memory, and in Showcase
  Scenarios on separate databases (`12bead2`).
- **P20. A plate could read as verified while containing a Gemini estimate.** *Solution:* a plate's label comes from all
  its foods (`952d1d6`).
- **P21. Every meal without a photo showed a stock kabsa picture,** even barcode products. *Solution:* removed; barcode
  meals show the pack photo, otherwise an icon; the confidence badge only on Gemini estimates.

**Integration and device**

- **P22. Networking between Mac, Pi and phone was unreliable** (USB-C networking stopped answering; a macOS privacy block
  looked like a network fault). *Solution:* Wi-Fi as the supported path, automatic reconnection, plain errors, the
  address on the touchscreen, the iPhone's Local Network permission (`3fb9523`, `7d54194`).
- **P23. Touchscreen buttons implied the wrong action** (Capture while the phone analysed; Capture on the result; an
  empty "Photo sent" screen). *Solution:* one Analyzing screen with a real Cancel, Save as a confirmed request
  (`692e811`).
- **P24. A photo could attach to the wrong food in a plate.** *Solution:* `step_id` (`952d1d6`).
- **P25. One capture asked Gemini twice.** The live poll saw the new photo and downloaded it while the Capture reply
  started the analysis, and the poll did not check again after its download. *Solution:* the poll checks again; pausing
  detection moved into the one place every capture passes. *Result:* a new test failed with 2 requests before the fix
  and passes with 1.
- **P26. Barcodes in scale photos were never read on the simulator.** A drink can on the real scale was analysed from its
  label. *Cause:* the barcode library refuses image analysis on the iOS simulator by design (Apple Vision on the Mac
  read the same photo). *Status:* works only on a real iPhone, not yet confirmed there. *Option:* read it on the Pi.
- **P27. Start at boot failed once, cause unknown.** *Action:* `start_all.sh` logs its output (`3139f8a`). A later boot
  probably started correctly; not certain.
- **P28. HealthKit with a free developer account.** Signing worked; a free install lasts 7 days, so the iPhone build
  must be reinstalled weekly.
- **P29. A package passed analysis but did not build** (`phosphor_flutter` on Flutter 3.47). Lesson: analysis is not a
  build.

**Data correctness**

- **P30. Data lost on every restart** (fat and fiber goals, tracking mode, notes, notice state). *Solution:* database v3
  (`3b2b262`).
- **P31. Sides lost on saving.** *Solution:* `meal_items`, v5 (`4b5b441`).
- **P32. A saved capture reopened after restart.** *Solution:* the last seen `event_id` is stored (`3b2b262`).
- **P33. A failed Gemini answer could lose a plate.** *Solution:* photos and grams kept, retry or name by hand
  (`4b5b441`).
- **P34. Unnamed plate foods counted as 0 kcal.** *Solution:* shown as Unknown (`0e19aa4`).
- **P35. Leftovers and Ramadan days broke totals.** *Solution:* totals use what was eaten; Ramadan's noon-to-noon day
  decides which day a meal belongs to.
- **P36. The doctor's PDF could not use the Arabic font.** The PDF library cannot read Thmanyah's CFF outlines, and the
  licence forbids converting it. *Solution:* HTML converted to PDF by the platform, which embeds the font as the
  licence allows for documents.
- **P37. A new user could avoid the under-18 rule by leaving during the profile.** *Solution:* they stay a new user until
  it is finished (`952d1d6`).

**Language, interface and testing**

- **P38. Arabic never really worked:** the layout flipped but text stayed English (locale not registered). *Solution:*
  registered and translated, including categories, dates and units (`12bead2`, `0e19aa4`).
- **P39. A screen transition rebuilt the screen beneath and lost its state** (found by a swipe test). *Solution:* the
  transition keeps the same widgets at rest and in motion; a test checks it.
- **P40. A test run wiped real saved meals on the simulator, twice.** *Solution:* integration tests run only on a
  throwaway simulator.
- **P41. A test failed because its seeded data aged.** *Solution:* it creates its own dated meals (`0e19aa4`).
- **P42. Documents described routes that did not exist.** *Solution:* an API page checked against the code (`43dcd74`).

---

## 10. Design decisions and trade-offs

### 10.1 Main decisions

| ID | Decision | Why | Cost or risk |
|---|---|---|---|
| D1 | Gemini estimates nutrition for every food | Home-cooked ingredients vary | The same photo can vary about 10% between runs |
| D2 | AI key on the phone side | Simple; the Pi holds no secret | A key can be extracted from a build: local test builds only; **must move behind a server before release** |
| D3 | Pi only weighs and photographs | Clear duties, easy testing | The phone must be reachable for calories to appear |
| D4 | Poll every 500 ms instead of push | Simple, survives reconnection | Up to 500 ms delay, constant small traffic |
| D5 | Automatic detection of each food, with a manual switch | Meets the integrated specification | Hands resting on the plate can be recorded; needs real trials |
| D6 | One Gemini request per meal at Done | Saves free quota; Gemini compares photos | Not measured against one request per food |
| D7 | Diary only on the phone, no accounts | Privacy, simplicity | Removing the app removes the diary |
| D8 | Save on the scale needs the phone's answer | The screen must never claim a save that did not happen | Needs the phone connected |
| D9 | Unknown is never shown as 0 | A wrong zero misleads | Totals can be partial, and say so |
| D10 | Barcode values as a second number source beside Gemini | Packaged food has exact values | Open Food Facts coverage of Saudi products unknown |
| D11 | Health warnings only for harmful limits, before eating, no pop-ups | Useful, not nagging | Thresholds are policy choices, not clinical advice |

### 10.2 Architecture review (no code changed)

A review listed eight ways to make the code easier to change and test. The two recommended first: one scale module
with typed values and one shared fake scale (six hand-written fakes exist); capture, plate and automatic detection as
one state machine (four logged capture bugs lived there; the controller has about 200 public members). None chosen or
built yet. It also found two **suspected** faults, read from the code and **not confirmed by running**: a plate's
"estimate" label may be lost after a restart, and in Ramadan mode the carb number on screen and in the warning may
disagree.

### 10.3 Competitor research (`docs/research/reports/Calorie app feature gaps.md`)

Users quit calorie apps over effort and distrust (a median 70% stop within 100 days across 18 studies). Photo-only AI
apps underestimated controlled meals by about 33% in an NIH feeding study (abstract); weighing removes the portion
error, leaving oil, edible fraction and dish identity. Gemini models were the least consistent in a 26,904-query test,
and confidence did not track accuracy. Rivals charge $45 to $100 a year for photo, voice, barcode and reports that
Miqdar gives free. A camera-scale competitor (Qalzy) exists, so Miqdar's difference is the work around the weight:
Arabic, Gulf dishes, leftovers, diabetes carbs, Ramadan and the doctor's report. In Saudi Arabia adult diabetes is about
23% (IDF) and prediabetes about 24%. This research led to spec #32.

---

## 11. Measured results (all real, all informal)

Use these for measured graphs. Each is small and informal; say so.

**A. First real captures with the current flow.** From the Pi's log, photo timestamp to the phone's result reaching
the scale (before the speed fix):

| Capture | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---|---|---|---|---|---|---|---|
| Seconds | 10 | 17 | 5 | 4 | 13 | 9 | 4 | 3 |

Median 7 s; 6 of 8 within 12 s. Excludes settling before the photo (at least 1 s). One confirmed by photo: an orange
biscuit, 34 g, 146 kcal (carbs 19.7 g, protein 1.8 g, fat 6.7 g, sugar 9.1 g), labelled as a Gemini estimate, no
reference value compared.

**B. Speed fix.**

| Measurement | Before | After |
|---|---|---|
| Same photo (banana, 185 g, 107 kcal), photo to result posted | 32 s (old build, iPhone) | 5 s (first fix, simulator) |
| iPhone, photo to Gemini's answer | 26 to 32 s | 2.8 s and 3.1 s (two captures) |
| iPhone stage breakdown | barcode 0.1 s; three model tries timed out at 8 s each; the fourth answered in 2.2 s | warm-up 0.4 s |
| Photo sent to Gemini | 1280×960, 350 to 420 KB | 768×576 (photos over 150 KB) |

**C. Variation of Gemini's estimate** (simulated scale, real Gemini, same photo and weight): 240 g gave 336 kcal and
443.6 kcal in different runs; a chicken kabsa 200 g + jareesh 120 g plate gave 448 and 403 kcal. About 10% or more.

**D. Free sugar from real Gemini requests:** see P6.

**E. Real scale checks:** connects, reads 0 g, Zero works, sensor OK, no throttling, refuses an empty plate; after the
last Pi update: real mode, 0 g, stable. Empty plate reads about 1.5 g until zeroed.

**F. Earlier informal results:** calorie error fell from 12.5% to 2.8% after the prompt was rewritten, on about 10
photos (commit `19775fa` says 25; that is wrong); a 243 g pomegranate took about 21 s on the older path.

**Not measured at all:** recognition accuracy on prototype images, calorie error against weighed reference foods,
added-food detection rate, weight accuracy, end-to-end time including the 5 s rest of automatic detection.

---

## 12. Requirements status

| Requirement | Owner | Status | Evidence and gaps |
|---|---|---|---|
| C1 Food recognition uses a cloud AI API | ICS | Met | Google Gemini, three-model fallback |
| C2 App talks to the AI service through a secure RESTful API | ICS | Partly | Gemini over HTTPS REST. But the key is in the app (test builds only), and the scale's own API is plain HTTP on the local network with an optional token |
| C3 5 V supply | EE | Team to confirm | |
| C4 Real-time load-cell acquisition without data loss | EE (software support) | Software in place | About 10 samples/s; `scale.py stream` logs sample rate and loss; no logged run |
| C5 Footprint 25×25 cm, height 35 cm | ME | Team to confirm | |
| S1 Recognition ≥80% | ICS | Not shown on the prototype | Real captures work, with known confusion of similar dishes; no labelled test set from the mounted camera |
| S2 App stores ≥90 days | ICS/SWE | Partly shown | The phone keeps all meals with no age limit; Insights has a 90-day view; a 90-day query test exists on the older server path |
| S3 Weight accuracy ±5 g | EE | Team to confirm | Recalibrated with 185 g; no accuracy series in the repository |
| S4 Power ≤17 W | EE | Team to confirm | |
| S5 Pi below 85 °C at 25 °C ambient | ME | Team to confirm | Only "no throttling" flags from software checks |
| S6 2 kg load, 5 kg overload protection | ME | Team to confirm | Software warns above 4.5 kg |
| IS1 End-to-end ≤12 s | Integrated | Promising, not formally shown | About 3 s photo to answer on the iPhone after the fix; 6 of 8 within 12 s before it. With automatic detection the clock includes 5 s at rest, and Gemini runs once at Done: the start and stop of the timing must be agreed |
| IS2 Detect and log each added food ≥90% for ≥20 g | Integrated | Built, not tested | Automatic detection built; trial log and scoring script ready (`docs/ADDITION_TRIALS.md`, 18 of 20 needed); **no real trial run** |
| IS3 Calorie error ≤±15% | Integrated | Not shown | Needs weighed foods with reference values (the SFDA's Saudi Food Composition Tables were suggested as a reference) |

---

## 13. Testing

| Suite | Count | What it covers |
|---|---|---|
| App unit and widget tests (`mobile/test`, 33 files) | 288 | Mixed plates, Gemini service (speed, one request per capture), scale sync, automatic detection (11 tests), body profile, health warnings, diabetes, Ramadan, leftovers, barcode, showcase, motion, database upgrades |
| Python tests (`backend/tests`) | 52 | Scale capture flow, plate session, touchscreen screens through a fake painter, database |
| End-to-end tests (`mobile/integration_test`) | 6 | Capture to saved meal, mixed plate, capture from another tab, Save from the scale, leftovers, health warning; the real app on an iOS simulator against a simulated scale |

Methods: a simulated scale (`--mock`); fake Gemini through an injected HTTP client; hardware tested through fake
modules; screen tours in English and Arabic, light and dark, on a throwaway simulator; code reviews of feature work;
work tracked as GitHub issues #1 to #44. `flutter analyze` clean. **Limit:** a pass on the simulated scale does not
prove the real scale works.

---

## 14. Open issues and next steps

1. **Formal acceptance tests with logs:** recognition on mounted-camera photos, end-to-end time with agreed start and
   stop, calorie error against weighed references, and 20 food-addition trials. These are the most important.
2. Mixed plates and automatic detection on real food on the real scale (issues #4, #5 open).
3. Voice description and delivered reminders on a real iPhone (issues #10, #13 open); barcode in scale photos on a real
   iPhone.
4. Start at boot: confirm with a power cycle.
5. Android never built.
6. Move the Gemini key behind a server before any release; decide on paid Gemini.
7. Confirm or fix the two suspected faults from the architecture review.
8. A public-repository security issue is waiting on a decision (credentials in old documents and history). Do not
   describe its content.

---

## 15. The work in numbers

| Item | Value |
|---|---|
| Commits since the Second Notebook | 124 |
| Lines changed in app and scale code | about 41,000 added, 17,700 removed |
| App code | about 24,000 lines of Dart in 50 files |
| Scale code | about 2,400 lines of Python |
| Test code | about 5,500 lines of Dart tests |
| Automated tests | 288 app, 52 Python, 6 end-to-end |
| GitHub issues | 44 (4 specifications, 40 tickets; 34 closed) |
| Phone database | version 12 |
| Languages and modes | English and Arabic; light and dark |

---

## 16. Suggested figures

Measured (may be drawn as real data, with their limits in the caption):
1. **Capture times** (section 11 A), with a dashed line at 12 s.
2. **Before and after the speed fix** (section 11 B): 26–32 s against 2.8 and 3.1 s on the iPhone; optionally the stage
   breakdown as a stacked bar (three 8 s timeouts plus 2.2 s, against 0.4 s warm-up plus about 2.5 s).
3. **Gemini run-to-run variation** (section 11 C).
4. **Commits per phase** (section 5: 4, 3, 63, 34, 20).
5. **Database version growth** (section 8.7).

Diagrams:
6. The architecture sequence in section 7.1.
7. The automatic detection flow: idle → weight rises ≥20 g → stable within 2 g for 5 s → record step (photo, added
   grams) → next food or Done → one Gemini request → Review → Save → wait for the plate to be cleared.
8. Save from the touchscreen as a request and answer (section 8.5).
9. The earlier proposed workflow beside what was built (section 4 table).

Screenshots, if the team supplies them: the app's result screen, Add Meal with automatic rows, the red warning card,
the touchscreen, the doctor's PDF, Showcase Scenarios.

---

## 17. Where to check things in the repository

| Topic | Path |
|---|---|
| Change-by-change log with what was tested | `AGENTS.md`, Change log |
| Full record of the first half of this period | `docs/REPORT_3_INPUT.md` |
| Scale, touchscreen, API | `app.py`, `hardware.py`, `scale.py`, `docs/API.md` |
| Capture flow, automatic detection | `mobile/lib/app_controller.dart` |
| Gemini prompt, validation, speed | `mobile/lib/services/gemini_service.dart`, `fast_http.dart` |
| Health warnings | `mobile/lib/services/alert_service.dart` |
| Diabetes, Ramadan, adaptive goal, water | `mobile/lib/models/` |
| Database and migrations | `mobile/lib/data/local_database.dart` |
| Design system | `docs/DESIGN.md` |
| Food-addition trial method | `docs/ADDITION_TRIALS.md`, `evaluation/addition_trials/` |
| Research | `docs/research/` |
| Specifications and tickets | GitHub issues #1, #14, #26, #32 and their tickets |
