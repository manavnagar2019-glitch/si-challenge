# Graffiti description prototype

This repository contains a Python BLIP prototype for producing one editable
graffiti description. It is not a SwiftUI or iPhone implementation. A successful
call returns `{"vlm": {"description": "..."}, "diagnostics": {...}}`. Operational
failures raise the module-local `DescriptionGenerationError`; callers must not
turn the exception into a generated description. Manual description entry is
the fallback.

The prototype does not classify images as graffiti or non-graffiti, and a
generic caption does not authorize a graffiti report. Frontends must let users
edit the description, choose a different photo, or cancel. Coordinate any
app-facing error/status envelope with Ani and Manav before changing the shared
interface.

Apple Vision text recognition is an iPhone photo-flow integration owned by
Manav. This Python prototype does not run Apple Vision or provide an iPhone OCR
result. A native recognizer must return legible text as an editable suggestion
only; it must not present recognized text as a full scene description or as
proof of graffiti. Manual entry remains the fallback when it finds no text.

## Setup

The implementation was tested with Python 3.14.2 and the versions pinned in
[`requirements.txt`](requirements.txt). Create a clean virtual environment:

```sh
python3.14 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
```

The first model initialization may download the pinned
`Salesforce/blip-image-captioning-base` checkpoint revision. Later calls in the
same process reuse its processor and model, and later processes may use the
local Hugging Face cache. Offline operation has not been verified.

## Run and test

Run the unit tests without downloading model weights:

```sh
python -m unittest Testing.test_main -v
```

Run the demo on one image; it writes `result.json` only after successful
generation:

```sh
python main.py Testing/Images/stylized_graffiti.jpg --output result.json
```

Run the separate, real-model five-image qualitative evaluation after installing
the requirements:

```sh
python Testing/run_evaluation.py
```

Each evaluation execution writes exact model descriptions and run metadata to a
new versioned directory under `Testing/Outputs/`. Existing results are not
overwritten. Old run folders were trimmed in si-challenge; only the SmolVLM2
prompt run that the tests check is kept. The BLIP processor performs its own model preprocessing; this
module applies EXIF orientation, converts to RGB, and does not crop the image.

The optional SmolVLM2 prompt comparison, exact run provenance, saved CPU
results, and app-integration contract are documented in
[`Testing/smolvlm2_handoff.md`](Testing/smolvlm2_handoff.md).