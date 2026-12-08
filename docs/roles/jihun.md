# jihun: the Swift app

Owner: Jihun. Folders: `Spotted/`, `Spotted.xcodeproj`, `Packages/SpottedCore/`.

## What's there now

- One Xcode project for iPhone (iOS 17+) and Mac (macOS 14+).
- `ReviewView.swift`: photo, location confirm, description, graffiti location dropdown, contact or anonymous, submit to the mock.
- `Packages/SpottedCore`: the report contract (`ReportContract.swift`), photo metadata and the mock client, with Swift tests.

## Next work

1. Add a **category picker**: Graffiti or Litter (pre-filled from Tim's suggestion, always editable).
2. For litter, show its two optional questions ("Where is the litter located?", "If park, is the trash barrel damaged, missing, or overflowing?") and hide anonymous (litter needs contact info).
3. Add a `LitterContract` next to `GraffitiContract` with IDs and labels from `mock-backend/litter-schema.json`, and tests against the mock's litter fixtures.
4. Build on a real iPhone and check the camera + GPS flow end to end.

Tests: `cd Packages/SpottedCore && swift test`, then build in Xcode for Mac and iPhone.
