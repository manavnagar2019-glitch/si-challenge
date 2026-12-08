# manav: GPS data from photos

Owner: Manav. Files: `tools/exif_gps.py`, `Packages/SpottedCore/Sources/SpottedCore/PhotoMetadata.swift`, `Spotted/LocationProvider.swift`.

## What's there now

- `tools/exif_gps.py`: the original Python script that reads latitude/longitude from a HEIC/JPEG.
- `PhotoMetadata.swift`: the Swift version the app uses (GPS + capture time from EXIF), with tests in `Packages/SpottedCore/Tests`.
- `LocationProvider.swift`: "Use my current location" when a photo has no GPS.

## Next work

1. Test with real iPhone photos (HEIC and JPEG, with and without Location turned on). Strip anything personal before committing test photos.
2. Handle missing or zero GPS cleanly and never swap in current location without the person tapping for it.
3. Report GPS accuracy when the photo has it (`gps.accuracy` in the schema).
4. Optional: warn when the point is outside City of Knoxville limits.

Same GPS rules apply to graffiti and litter (both require a location).

Tests: `cd Packages/SpottedCore && swift test` (Mac), `python3 tools/exif_gps.py photo.heic`
