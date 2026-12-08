# tim: image classification and description

Owner: Timothy. Folder: `vision/`.

## What's there now

- `vision/main.py`: BLIP description (default, CPU).
- `vision/smolvlm_backend.py`: SmolVLM2 (opt-in, better descriptions, ~90-150 s per image on CPU).
- `vision/Testing/`: test images, saved outputs and unit tests.
- The Mac app calls `vision/main.py` through `Spotted/VisionService.swift` and expects `{"vlm": {"description": "..."}}`.

## Next work

1. Add litter: decide between **graffiti**, **litter** or **neither** for a photo, and return it alongside the description. Never guess a category you are unsure of; say "uncertain" and let the person pick.
2. Update the prompt so descriptions cover visible litter as well as graffiti (no invented quantities or ownership).
3. Add a few litter test photos (your own or freely licensed, no people or plates) to `vision/Testing/Images/` and record results.
4. Agree the output shape with Ani (`schemas/vision-fragment.schema.json`) before changing it.

## Rules

- Models run locally. Don't send photos to an outside API without the team agreeing first.
- Don't commit `.venv` or downloaded model files.

Tests: `cd vision && python3 -m unittest Testing.test_main Testing.test_smolvlm`
