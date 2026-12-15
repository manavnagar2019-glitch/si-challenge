# Spot-it: `jihun` branch (app design and UI)

**Owner:** Jihun (the title page is moving to Manav)

This branch is where Jihun works on how the Swift app looks.

## What's on this branch that isn't on `main` yet

**Animated splash screen design** in `design/`:

- `design/splash/NOTES.md`: the Figma Make link and the on-screen text ("URBAN DISCOVERY", "WIPING THE SLATE CLEAN...", "FINDING THE GOOD STUFF"). Not tested on a device yet.
- `design/source/`: the React + Vite code Figma Make exported, so you can see the animation in a browser. It is a design reference, not part of the Swift app.

## See the design

```sh
cd design/source
npx pnpm install
npx pnpm dev          # open the link it prints
```

## The Swift app

The app itself is in `Spotted/`, `Spotted.xcodeproj` and `Packages/SpottedCore/`, the same as on `main`. To run it, `open Spotted.xcodeproj`, set your Team under Signing & Capabilities, pick **My Mac** and press ▶. Swift tests: `cd Packages/SpottedCore && swift test`.

## Next up

Build the splash screen in SwiftUI, then the title page with categories: potholes, litter, damaged signs, overgrown lots / overflowing garbage (roadmap item 2, moving to Manav).


## Merging into main

This README is only for this branch. When you merge into `main`, keep `main`'s README (the overall one) and drop this file's changes.

See [the main README](https://github.com/manavnagar2019-glitch/si-challenge/blob/main/README.md) for the whole app, one-time setup and the team roadmap.
