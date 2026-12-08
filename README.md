# Spot-it

Report **graffiti or litter** in the City of Knoxville: take a photo, the app finds where it is, Gemini says what it is and describes it, and the report goes to a **synthetic mock** of the City's service (never the real City).

## Branches

| Branch | Who | Job | Files |
| --- | --- | --- | --- |
| `main` | everyone | Shared City IDs and labels | `knoxville-citysourced-mapping-v1.0.0.json` |
| `tim` | Timothy | Image classification with Gemini | `vision/` |
| `manav` | Manav | GPS from photos | `gps.py` |
| `ani` | Ani | Report JSON + the mock backend | `schemas/`, `tests/`, `mock-backend/` |
| `jihun` | Jihun | Swift app for iPhone and Mac | `Spotted/`, `Spotted.xcodeproj`, `Packages/`, `Config/` |

Each branch adds only its own files on top of `main`, so they merge into `main` without conflicts.

## Test it on a Mac

**Once:** install Xcode 16+ (App Store) and [Homebrew](https://brew.sh), then in Terminal:

```sh
brew install node python git
cd ~/Desktop
git clone https://github.com/manavnagar2019-glitch/si-challenge.git
cd si-challenge
```

Switch to a branch with `git checkout <branch>` and follow its section.

### manav: GPS

```sh
git checkout manav
python3 -m venv .venv && .venv/bin/pip install pillow pillow-heif
.venv/bin/python gps.py ~/Desktop/some-iphone-photo.heic
```

Prints latitude and longitude, or says the photo has no GPS. (AirDrop a photo from your iPhone with Location on.)

### tim: Gemini classification

Get a free API key at https://aistudio.google.com/apikey. **Never commit it.** The photo is sent to Google.

```sh
git checkout tim
cd vision
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python -m unittest Testing.test_main      # offline tests, no key needed
export GEMINI_API_KEY=paste-your-key-here
.venv/bin/python main.py ~/Desktop/some-photo.jpg
```

Prints `Category: graffiti`, `litter`, `neither` or `uncertain`, and a one-sentence description.

### ani: report JSON and mock backend

```sh
git checkout ani
cd mock-backend && npm test              # expect "# fail 0"
npm start                                # mock runs at http://127.0.0.1:3000
```

In a second Terminal window:

```sh
cd ~/Desktop/si-challenge/mock-backend
curl -s -X POST http://127.0.0.1:3000/api/submit -H 'Content-Type: application/json' --data @fixtures/valid-anonymous.json
curl -s -X POST http://127.0.0.1:3000/api/submit -H 'Content-Type: application/json' --data @fixtures/valid-litter-minimal.json
```

Both answer `{"status":"received"}`. Stop the mock with Control-C. Schema tests:

```sh
cd ~/Desktop/si-challenge
python3 -m venv .venv && .venv/bin/pip install -r schemas/requirements.txt
.venv/bin/python tests/test_internal_contract.py
```

### jihun: the app

```sh
git checkout jihun
open Spotted.xcodeproj
```

1. In Xcode click the blue **Spotted** project ▸ target **Spotted** ▸ **Signing & Capabilities** ▸ **Team** ▸ your Apple ID (free is fine). If the bundle ID is taken, change `com.team2.spotit` to `com.yourname.spotit`.
2. **Mac:** pick **My Mac** at the top and press ▶. Choose a photo, enter or confirm the location, write a description, pick the location type, choose Anonymous and **Submit**.
3. **iPhone:** plug it in and tap Trust, turn on Settings ▸ Privacy & Security ▸ **Developer Mode**, pick the iPhone in Xcode and press ▶. The first time, trust your Apple ID under Settings ▸ General ▸ VPN & Device Management. The iPhone sends to the hosted mock, so it needs internet. With a free Apple ID, press ▶ again every 7 days.
4. Swift tests: `cd Packages/SpottedCore && swift test`. Two tests skip until `ani` is merged, because they compare against the mock's fixtures.

**Using Tim's AI from the app (Mac only):** merge `tim` in (`git merge tim`), set up `vision/.venv` as in Tim's section, and in Xcode go to Product ▸ Scheme ▸ Edit Scheme ▸ Run ▸ Environment Variables and add `GEMINI_API_KEY`. Then **Suggest a description with AI** works.

**Trying everything together:** make a scratch branch and merge all four: `git checkout -b all main && git merge tim manav ani jihun`.

## Rules

- Graffiti (request type 1046187) and Litter (1063426) only. Litter can't be anonymous.
- Only synthetic test data goes to the mock. No real City endpoints.
- Never commit API keys, `.venv` folders or personal photos.
