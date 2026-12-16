# Spot-it

Spot-it lets anyone in Knoxville report **graffiti or litter** in a few taps: take a photo, the app finds where it was taken, Gemini suggests a short description, and the report is sent to a **synthetic mock** of the City's 311 service (never the real City).

## How the pieces fit

```
 photo ──► Swift app (Spotted/) ──► Gemini helper (vision/) ──► editable description
              │   reads GPS, builds the report with SpottedCore
              ▼
        report JSON (schemas/) ──► mock backend (mock-backend/) ──► {"status":"received"}
```

| Folder | What it is | Owner |
| --- | --- | --- |
| `Spotted/`, `Spotted.xcodeproj`, `Config/` | The SwiftUI app for iPhone and Mac: photo picker/camera, location, review form, submit | Jihun (UI now with Manav) |
| `Packages/SpottedCore/` | Swift logic with no UI: photo GPS (`PhotoMetadata`), the report format (`ReportContract`), sending to the mock (`MockSubmission`), plus XCTest tests | Jihun / Manav |
| `vision/` | Python helper that asks Gemini to describe the photo. The Mac app runs it when you tap **Suggest a description with AI** | Tim |
| `schemas/`, `tests/` | JSON Schemas for a report (draft, submit-ready, vision result) and Python tests that check example reports against them | Ani |
| `mock-backend/` | Tiny Node server with no dependencies that checks a report and answers like the City would. Also hosted on Railway for the iPhone | Ani |
| `knoxville-citysourced-mapping-v1.0.0.json` | How our fields map onto the City's CitySourced request types | everyone |

Each person has a branch (`tim`, `manav`, `ani`, `jihun`) and merges into `main` when a piece is ready. `main` is the whole app.

## Setup (once, on a Mac)

Install Xcode 16 or newer from the App Store and [Homebrew](https://brew.sh), then:

```sh
brew install node python git
cd ~/Documents/GitHub          # or anywhere you like
git clone https://github.com/manavnagar2019-glitch/si-challenge.git
cd si-challenge
```

Get a free Gemini API key at https://aistudio.google.com/apikey and set up the helper:

```sh
cd vision
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
echo "GEMINI_API_KEY=paste-your-key-here" > .env     # git ignores this file
cd ..
```

**Never commit the key.** Keep it in `vision/.env`, not in Xcode's scheme settings (that file is committed).

## Run and test each piece

### Swift app

```sh
open Spotted.xcodeproj
```

1. Click the blue **Spotted** project ▸ target **Spotted** ▸ **Signing & Capabilities** ▸ **Team** ▸ your Apple ID (free is fine). If the bundle ID is taken, change `com.team2.spotit` to `com.yourname.spotit`.
2. **Mac:** pick **My Mac** and press ▶. Choose a photo, confirm the location (or type one like `35.9606, -83.9207`), tap **Suggest a description with AI**, edit it, pick where it is, choose Anonymous, set **Send to ▸ Local mock on this Mac** and **Submit**.
3. **iPhone:** plug it in, turn on Settings ▸ Privacy & Security ▸ **Developer Mode**, pick the iPhone in Xcode and press ▶. The first time, trust your Apple ID under Settings ▸ General ▸ VPN & Device Management. The iPhone sends reports to the hosted mock (needs internet). For the AI button on the iPhone, see **AI descriptions on iPhone** below. With a free Apple ID, press ▶ again every 7 days.

Swift tests (no Xcode window needed):

```sh
cd Packages/SpottedCore && swift test
```

### Gemini helper (`vision/`)

```sh
cd vision
.venv/bin/python -m unittest gemini_feature.test_feature                 # offline, no key needed
.venv/bin/python main.py ~/Desktop/some-photo.jpg --category litter      # live, sends the photo to Google
```

It prints a short description and saves it to `result.json`. `--category` is `graffiti` (default) or `litter`. If the main Gemini model is busy it retries once with a backup model.

### Mock backend (`mock-backend/`)

Needs Node 22.12 or newer.

```sh
cd mock-backend
npm test          # expect "# fail 0"
npm start         # runs at http://127.0.0.1:3000, stop with Control-C
```

From a second Terminal window, send example reports:

```sh
cd mock-backend
curl -s -X POST http://127.0.0.1:3000/api/submit -H 'Content-Type: application/json' --data @fixtures/valid-anonymous.json
curl -s -X POST http://127.0.0.1:3000/api/submit -H 'Content-Type: application/json' --data @fixtures/valid-litter-minimal.json
```

Both answer `{"status":"received"}`.

#### AI descriptions on iPhone (`POST /api/describe`)

The iPhone can't run the Python helper, so it sends the photo to `mock-backend` on your Mac, which asks Gemini (same prompt and models as `vision/`). The key stays on the Mac: it's read from `GEMINI_API_KEY` or `vision/.env`.

1. On the Mac: `cd mock-backend && npm start` (it listens on your Wi-Fi too).
2. Find the Mac's name: System Settings ▸ General ▸ Sharing ▸ **Local hostname** (like `my-mac.local`).
3. In the iPhone app, on the same Wi-Fi, take a photo, enter `my-mac.local:3000` as the **AI server**, and tap **Suggest a description with AI**. Allow **Local Network** when iOS asks.

The hosted Railway mock doesn't have this route.

#### Submitted reports spreadsheet

When `mock-backend` runs with `npm start`, every report it accepts is saved as a row (time, category, description, answers, coordinates, map link, contact). The hosted Railway mock doesn't save anything.

- **Always:** `mock-backend/reports.csv` on the Mac (git-ignored). Opens in Numbers, Excel or Google Sheets.
- **Google Sheet you can open anywhere (optional, once):**
  1. Make a new Google Sheet, then **Extensions ▸ Apps Script**. Replace the code with `mock-backend/google-sheet/Code.gs` and save.
  2. **Deploy ▸ New deployment ▸ Web app**, Execute as **Me**, Who has access **Anyone**. Authorize it and copy the web app URL.
  3. Create `mock-backend/.env` with `SHEET_WEBHOOK_URL=<that URL>` (git-ignored, never commit it) and restart `npm start`.

To send from the app: pick **Send to ▸ My Mac (saves to the spreadsheet)**. On iPhone, enter the Mac's address (`my-mac.local:3000`, same as the AI server). Submission still works if the Google Sheet is down; the row is in the CSV.

### Report schemas (`schemas/`, `tests/`)

```sh
python3 -m venv .venv && .venv/bin/pip install -r schemas/requirements.txt
.venv/bin/python tests/test_internal_contract.py
```

## Roadmap / who owns what

From the team whiteboard (Dec 15):

1. **Ani's form needs testing for new features** (Ani). Check the report form and schemas still pass as the app grows.
2. **UI: title page with categories** (moving from Jihun to Manav): potholes, litter, damaged signs, overgrown lots / overflowing garbage. Jihun's animated splash screen design is on the `jihun` branch under `design/`. Today the app only sends graffiti, and has no category picker, so litter can't be sent from the app yet.
3. **Video needs to be redone** (Manav and Tim).
4. **City limits boundaries / property type tagging, the "fireplace idea"** (Manav). A first city-limits check (only accept locations inside Knoxville) is on the `manav` branch and is not built or tested yet.

## Rules

- Graffiti (request type 1046187) and Litter (1063426) are the only types wired up so far. Litter reports can't be anonymous.
- Only synthetic test data goes to the mock. No real City endpoints.
- Never commit API keys, `.venv` folders or personal photos.
