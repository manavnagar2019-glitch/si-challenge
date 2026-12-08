# Team branches

Each student works on their own branch and opens a pull request into `main` when a piece is ready. Manav reviews and merges.

| Branch | Student | Owns | Main folders |
| --- | --- | --- | --- |
| `tim` | Timothy | Image classification and description (graffiti or litter) | `vision/` |
| `manav` | Manav | GPS and capture time from photos | `tools/exif_gps.py`, `Packages/SpottedCore/Sources/SpottedCore/PhotoMetadata.swift`, `Spotted/LocationProvider.swift` |
| `anu` | Ani | The report JSON and submitting it to the mock backend | `schemas/`, `tests/`, `mock-backend/` |
| `jihun` | Jihun | The Swift app (iPhone + Mac) | `Spotted/`, `Spotted.xcodeproj`, `Packages/SpottedCore/` |

Scope is **Graffiti Complaint and Litter only** (spec v2.2.0). No other City categories.

How each piece fits together:

1. Photo → **manav** reads GPS + capture time.
2. Photo → **tim** returns `{category: graffiti|litter|none, vlm.description}` as an editable suggestion.
3. **anu** turns the reviewed answers into the internal report JSON, validates it, and maps it to the CitySourced-shaped payload the mock accepts.
4. **jihun** shows it all in the app, lets the person correct it, and submits.

Before you push: run `scripts/test-all.sh` (or at least the tests for your folder). Never commit `.venv`, model weights, API keys or personal photos.

See your own page: [tim](tim.md) · [manav](manav.md) · [anu](anu.md) · [jihun](jihun.md).
