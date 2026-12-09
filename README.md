# Spot-it

Report **graffiti or litter** in the City of Knoxville: take a photo, the app finds where it is, Gemini says what it is and describes it, and the report goes to a **synthetic mock** of the City's service (never the real City).

## Branches

| Branch | Who | Job | Files |
| --- | --- | --- | --- |
| `main` | everyone | Shared City IDs and labels | `knoxville-citysourced-mapping-v1.0.0.json` |
| `tim` | Timothy | Photo descriptions with Gemini | `vision/` |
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

### tim: Gemini descriptions

Get a free API key at https://aistudio.google.com/apikey. **Never commit it.** The photo is sent to Google.

```sh
git checkout tim
cd vision
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python -m unittest gemini_feature.test_feature gemini_feature.test_evaluate_images   # offline, no key
echo "GEMINI_API_KEY=paste-your-key-here" > .env     # git ignores this file
.venv/bin/python main.py Testing/Images/litter/litter_grass.jpg --category litter
```

Prints a short, editable description and saves it to `result.json`. `--category` is `graffiti` (the default) or `litter`; it tells Gemini what the person picked, and Gemini still describes whatever it sees. If Gemini 3.5 Flash-Lite is busy (HTTP 429 or 503), it retries once with Gemini 2.5 Flash-Lite.

To describe every test photo in `Testing/Images` and save the results:

```sh
.venv/bin/python -m gemini_feature.evaluate_images      # results go in Testing/Outputs/
```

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

## Test the whole app together

The four branches are separate, so first combine them into one scratch branch on your Mac. This doesn't change anything on GitHub.

**1. Combine the branches** (run inside `si-challenge`):

```sh
git checkout main && git pull
git fetch origin tim manav ani jihun
git checkout -b all-together
git merge --no-edit origin/tim origin/manav origin/ani origin/jihun
```

If git asks who you are, run `git config --global user.name "Your Name"` and `git config --global user.email you@example.com`, then run the merge line again.

**2. Set up Tim's Gemini helper and your key** (once):

```sh
cd vision
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
echo "GEMINI_API_KEY=paste-your-key-here" > .env     # git ignores this file
cd ..
```

**3. Start the mock backend** in its own Terminal window and leave it running:

```sh
cd ~/Desktop/si-challenge/mock-backend
npm start
```

**4. Open the app:**

```sh
open Spotted.xcodeproj
```

Set your Team under Signing & Capabilities as described above, pick **My Mac**, and press ▶. The app finds your key in `vision/.env`. (Don't put the key in Xcode's scheme settings, because that file is committed.)

**5. Send a graffiti report:**

1. Choose a photo of graffiti.
2. If the photo has GPS the location fills in. If not, type coordinates such as `35.9606, -83.9207`. Then confirm the location.
3. Tap **Suggest a description with AI**. Gemini fills in an editable description. Check or edit it.
4. Pick where the graffiti is, choose Anonymous, set **Send to** ▸ **Local mock on this Mac**, and tap **Submit**. You should see that the mock accepted it, and the mock's Terminal window logs the request.

**6. Send a litter report.** The app doesn't have a Litter screen yet (that's Jihun's next task), so for now send one straight to the running mock from a second Terminal window:

```sh
cd ~/Desktop/si-challenge/mock-backend
curl -s -X POST http://127.0.0.1:3000/api/submit -H 'Content-Type: application/json' --data @fixtures/valid-litter-both.json
```

It answers `{"status":"received"}`. To check that Gemini describes litter, run `vision/.venv/bin/python vision/main.py some-litter-photo.jpg --category litter`. It should print a sentence about the trash it sees.

**7. iPhone:** pick your iPhone in Xcode and press ▶ (steps in jihun's section). The iPhone can take a photo and use your current location, but it always sends to the hosted mock, and the AI button only works on the Mac.

**Note:** the app reads photo GPS with its own Swift code (`PhotoMetadata.swift`). Manav's `gps.py` does the same job and is used for testing from the command line.

When you're done: `git checkout main && git branch -D all-together`.

## Rules

- Graffiti (request type 1046187) and Litter (1063426) only. Litter can't be anonymous.
- Only synthetic test data goes to the mock. No real City endpoints.
- Never commit API keys, `.venv` folders or personal photos.
