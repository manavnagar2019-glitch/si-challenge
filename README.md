# Spot-it: `manav` branch (location and city limits)

**Owner:** Manav

This branch is where Manav works on location: making sure a report is somewhere the City of Knoxville can act on.

## What's on this branch that isn't on `main` yet

**Knoxville city-limits check** (not built or tested in Xcode yet):

- `Packages/SpottedCore/Sources/SpottedCore/KnoxvilleCityLimits.swift`: checks if a latitude/longitude is inside Knoxville.
- `KnoxvilleCityLimitsData.swift`: the city boundary, from the Tennessee Comptroller's City Boundaries layer (about 10 m accurate).
- `ReviewView.swift`: the review screen says why and won't confirm a location outside the city, whether it came from the photo, your current location or typing.
- `ReportContract.swift`: refuses to build a report outside the city (`outsideCityLimits`).
- `Tests/SpottedCoreTests/KnoxvilleCityLimitsTests.swift`: tests for points inside and outside.

## Test it

```sh
cd Packages/SpottedCore && swift test
```

Then `open Spotted.xcodeproj`, run on **My Mac**, and try `35.9653, -83.9192` (Market Square, accepted) and `36.1627, -86.7816` (Nashville, refused). If both work, merge into `main`.

## Next up

Property type tagging, the "fireplace idea" (roadmap item 4). Manav also takes over the title page with categories from Jihun (item 2) and redoes the video with Tim (item 3).


## Merging into main

This README is only for this branch. When you merge into `main`, keep `main`'s README (the overall one) and drop this file's changes.

See [the main README](https://github.com/manavnagar2019-glitch/si-challenge/blob/main/README.md) for the whole app, one-time setup and the team roadmap.
