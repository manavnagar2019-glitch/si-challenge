# Spot-it

Spot-it is the team_2 entry for the Pres AI Challenge 26-27 (SI challenge): an app for reporting **graffiti and litter** inside City of Knoxville limits. You take or pick a photo, check the location and description, choose where the graffiti is, and send the report to a **synthetic mock** of the City's CitySourced service. Nothing is ever sent to the City.

The app runs on **iPhone and Mac** from one Xcode project. (The Xcode project, target and Swift package still use the internal name `Spotted`; the app shows as **Spot-it**.)

Scope is **Graffiti Complaint + Litter only** ([spec v2.2.0](Knoxville-CitySourced-Shared-Spec-v2.2.0.md)). The mock backend accepts both; the app's Litter screen is the next piece of work.

## Branches

| Branch | Who | What |
| --- | --- | --- |
| `main` | everyone | Shared, working baseline. Changes arrive by pull request. |
| `tim` | Timothy | Image classification and description (`vision/`) |
| `manav` | Manav | GPS data from photos |
| `anu` | Ani | Report JSON + submitting to the mock backend (`schemas/`, `mock-backend/`) |
| `jihun` | Jihun | The Swift app (`Spotted/`, `Packages/SpottedCore/`) |

Each role has a page in [`docs/roles/`](docs/roles/README.md) with what's there now and what's next.

## What's in this repo

| Folder | What it is | From |
| --- | --- | --- |
| `Spotted/` | The SwiftUI app (iPhone + Mac) | PR #8 review screen, extended |
| `Spotted.xcodeproj` | Xcode project, one target for iOS 17+ and macOS 14+ | new |
| `Packages/SpottedCore/` | Report translation, photo GPS reading, mock client, Swift tests | PR #8 logic + manav-dev GPS idea |
| `mock-backend/` | Synthetic-only Node mock of the City endpoint (graffiti + litter), with tests | feat/litter-mock-backend |
| `schemas/`, `tests/` | Internal report JSON schemas and contract tests | anirudh-dev |
| `vision/` | Python AI description prototype (BLIP default, SmolVLM2 opt-in) | timothy-dev |
| `tools/exif_gps.py` | Original Python EXIF GPS script, kept for reference | manav-dev |
| `Knoxville-CitySourced-Shared-Spec-v2.2.0.md` | Active spec: graffiti + litter, layered on v2.1.0 | feat/litter-mock-backend |
| `Knoxville-CitySourced-Shared-Spec-v2.1.0.md`, `knoxville-citysourced-mapping-v1.0.0.json` | Graffiti contract and captured City mapping. The mapping wins conflicts. | main |
| `docs/roles/` | One page per branch/student | new |

## What the app does

1. **Photo.** On iPhone: **Take photo** (camera) or **Choose from Photos**. On Mac: **Choose from Photos**, **Choose image file…**, or **File ▸ Import from iPhone ▸ Take Photo** to shoot with your iPhone through Continuity Camera.
2. **Location.** If the photo has GPS, the coordinates fill in automatically. A photo taken with the in-app camera has no GPS, so tap **Use my current location** if you are standing at the graffiti, or type coordinates. You must confirm the location. Editing anything afterwards un-confirms it.
3. **Description.** Type it yourself. On Mac you can tap **Suggest a description with AI**. This runs the team's Python model on your Mac and shows an editable suggestion. AI is optional, and if it fails you just type.
4. **Where is the graffiti located?** The seven exact City options, including Unknown.
5. **Contact.** Anonymous, or first + last name plus a valid email or phone.
6. **Submit.** Sends the mapped CitySourced-shaped JSON to the mock. The photo is never uploaded. "Accepted by the mock" does not mean the City got a report.

iPhone always uses the hosted HTTPS mock. Mac can use the hosted mock or `mock-backend` running locally.

**New to this? Follow [TESTING.md](TESTING.md)** for step-by-step testing on a Mac and iPhone.

## Run it in Xcode

Needs Xcode 16 or newer.

1. Open `Spotted.xcodeproj`.
2. Select the **Spotted** target ▸ **Signing & Capabilities** ▸ choose your **Team** (a free Apple ID works). If Xcode says the bundle ID is taken, change `com.team2.spotted` to something unique, for example `com.yourname.spotted`.
3. Pick a run destination:
   - **My Mac**: press Run.
   - **Your iPhone**: plug it in (or pair it over Wi-Fi), pick it from the destination menu and press Run. The first time, enable Developer Mode on the phone (Settings ▸ Privacy & Security ▸ Developer Mode) and trust your developer certificate (Settings ▸ General ▸ VPN & Device Management). With a free Apple ID, the app must be re-installed every 7 days.
   - **iPhone simulator**: works, but the simulator has no camera. Use Choose from Photos.

### Optional: local mock on the Mac

```sh
cd mock-backend
npm start          # Node 22.12+, listens on http://127.0.0.1:3000
```

Then in the Mac app set **Send to** to **Local mock on this Mac**.

### Optional: AI descriptions on the Mac

The Mac app runs `vision/main.py` with `vision/.venv/bin/python`. Set that up once (Python 3.12+ from python.org or Homebrew; tested with 3.14):

```sh
cd vision
python3 -m venv .venv
.venv/bin/pip install -r requirements-smolvlm.txt
```

The first run downloads the model (about 1 GB) and can take several minutes on CPU. If you moved the repo after building, or keep Python elsewhere, set `SPOTTED_REPO_ROOT` and/or `SPOTTED_VISION_PYTHON` under Product ▸ Scheme ▸ Edit Scheme ▸ Run ▸ Environment Variables. AI description is not available on iPhone yet: the model is Python on CPU, which can't run on a phone.

## Tests

```sh
scripts/test-all.sh
```

This runs everything the machine supports:

- `mock-backend`: `npm test` (301 tests, graffiti + litter)
- Contract: `python3 tests/test_internal_contract.py` (needs `pip install -r requirements.txt`)
- Vision: `cd vision && python3 -m unittest Testing.test_main Testing.test_smolvlm`. Needs Pillow. The 6 SmolVLM2 adapter tests also need PyTorch.
- Swift (Mac only): `cd Packages/SpottedCore && swift test`. Checks the app's payload field-for-field against the mock's fixtures, checks the IDs and labels against the captured mapping, and covers photo GPS parsing and mock responses.
- Xcode (Mac only): builds the app for Mac and the iPhone simulator.

## Rules the code follows

These come from the v2.2.0 spec:

- Graffiti (request type 1046187) and Litter (1063426) only. Litter cannot be anonymous. The app implements graffiti today: description field 1046129, location dropdown 1048866 with all seven options, `AppVersion` literal 3654, all in `GraffitiContract` and tested against the mapping. Litter IDs live in `mock-backend/litter-schema.json`.
- No production writes. The only endpoints are the hosted mock and the local mock, with no City fallback.
- The app doesn't ask about property ownership. `IsPrivate` uses the spec's initial fallback `false`, which is about report privacy, not ownership.
- Photo GPS is never replaced silently with current location. Current location is used only when the person taps for it.
- Capture time comes from the photo's metadata, or "now" for a photo just taken. It is never the time the photo was picked.
- Use synthetic data only with the mock.

## Known limitations

- AI description works only on the Mac, through the local Python helper.
- The address is free text. It isn't geocoded or checked against City limits.
- The internal report object in `schemas/` is the agreed contract, but the app currently goes straight from the form to the mapped payload. It doesn't build or validate that object at runtime.
- The hosted mock is the mentor's Railway service. Its availability isn't guaranteed.
