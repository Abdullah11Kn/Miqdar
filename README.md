<div align="center">

# Miqdar (مقدار)

**A smart kitchen scale and mobile app that recognizes your food, weighs it and tells you exactly what you're eating.**

Senior capstone project · Flutter · Python · Gemini Vision · Raspberry Pi

</div>

---

## What it does

Put a plate on the Miqdar scale. A camera captures the dish, AI recognizes it (including Saudi dishes like kabsa, mandi, jareesh and saleeg), and the scale's exact weight is used to calculate calories and nutrients from a verified nutrition database. The meal appears in the mobile app, which tracks your daily goals, warns you when you approach limits such as sodium or sugar, and suggests meals with a clear explanation of why.

## Results

Food recognition was benchmarked on **400 labeled images** across 35 dishes ([full report](evaluation/EVALUATION_400_REPORT.md)):

| Metric | Result |
| --- | --- |
| Top-1 accuracy | **87.0%** |
| Top-3 accuracy | **96.0%** |
| Macro F1-score | **90.4%** |
| Cooking method identified | **94.2%** |
| Mean recognition time | **2.6 s** (P95: 3.4 s) |

Saudi traditional dishes reached 97.4% top-3 accuracy. Most errors were between visually similar rice dishes, such as mandi and kabsa.

## Features

- **Food recognition:** Gemini Vision returns ranked dish candidates in Arabic and English. The AI only names the food: nutrition values always come from the database, never from the model.
- **Accurate nutrition:** calories, protein, carbs, fat, fiber, sugar, sodium and potassium, scaled by the real weight against a database built from SFDA and USDA references (38 foods, 197 Arabic and English aliases).
- **Health alerts:** warnings as you approach daily limits, with thresholds for conditions like diabetes and hypertension.
- **Explainable recommendations:** meal suggestions based on your goals, exclusions and the last 14 days of meals, with the reasons shown.
- **History and trends:** 90+ days of meal history, charts and goal tracking, stored on the device and usable offline.
- **Scale device:** a Raspberry Pi 4B with an HX711 load cell, camera and 3.5" touchscreen, which pairs with the phone and syncs meals live.
- **Speed and cost:** images are downscaled before upload, repeated scans are cached, and the app falls back to a second model when the first is rate-limited.

## Architecture

```mermaid
flowchart TD
  A["Smart scale + camera (Raspberry Pi)"] --> C
  B["Flutter mobile app"] -->|"POST /recognize (image + weight)"| C["Python REST backend"]
  C -->|"Classify dish"| D["Gemini Vision"]
  D -->|"Ranked candidates"| C
  C -->|"Match food, scale nutrients by weight"| E["SQLite nutrition database (SFDA + USDA)"]
  E --> F["Alert engine"]
  F -->|"Nutrients + alerts"| B
  E -->|"Meal history + health profile"| G["Recommendation engine"]
  G -->|"Explained suggestions"| B
```

## Tech stack

| Layer | Technology |
| --- | --- |
| Mobile app | Flutter (Dart), sqflite for offline storage |
| Backend | Python REST API, SQLite |
| AI | Google Gemini Vision (`gemini-3.1-flash-lite`) |
| Hardware | Raspberry Pi 4B, HX711 load cell, Pi camera, Waveshare 3.5" touchscreen |
| Evaluation | Python scripts for accuracy, F1 and latency benchmarks |

## Repository structure

```
├── app.py                 # Scale device app: touchscreen UI + embedded REST API
├── hardware.py, scale.py  # Load cell and camera drivers (from the EE team)
├── backend/               # REST API: recognition, nutrition, alerts, recommendations + tests
├── mobile/                # Flutter mobile app + tests
├── database/              # SQLite database, schema, seed data and build scripts
├── evaluation/            # 400-image benchmark, metrics and reports
└── docs/                  # API contract, design mapping, setup and verification
```

## Run it

Requirements: Python 3.10+, Flutter, and a Gemini API key.

```bash
cp .env.example .env          # add your GEMINI_API_KEY
pip install -r requirements.txt
./start_server.sh             # backend on http://localhost:8080

cd mobile
flutter run                   # or: flutter run -d chrome
```

Run all backend and Flutter checks with `./run_checks.sh`. On a computer without the scale hardware, `app.py` uses a simulated scale and sample images.

## Documentation

| Document | Contents |
| --- | --- |
| [API.md](API.md) | REST endpoints with request and response examples |
| [HARDWARE_INTEGRATION.md](HARDWARE_INTEGRATION.md) | How the scale, AI, database and app connect |
| [DESIGN.md](DESIGN.md) | Visual design system |
| [CHANGELOG.md](CHANGELOG.md) | Release notes |
| [AGENT_HANDOVER.md](AGENT_HANDOVER.md) | Full developer handover guide |

## Team

Built as a senior capstone project together with an Electrical Engineering team, who designed the scale hardware and its drivers.
