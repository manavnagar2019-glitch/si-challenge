# Vision helper

The Python helper generates an editable description for a local photo with
Gemini. It is currently used by the macOS app through a Python subprocess; it
is not a network service and cannot provide live AI captions to the iPhone app.

## Input and result

From `vision/`, call `generate_description(image_path, selected_category=...)`
or run the CLI with a positional photo path and `--category`. The category is
`graffiti` or `litter`; it defaults to `graffiti`. The Python function accepts
a filesystem path (`str` or `PathLike`), applies the photo's EXIF orientation,
and converts it to RGB before sending it to Gemini. The CLI writes
`result.json` by default, or to the path passed with `--output`.

The returned JSON has this shape:

```json
{
  "vlm": {
    "description": "A blue painted tag on a brick wall."
  },
  "diagnostics": {
    "model": "model used",
    "model_revision": null,
    "selected_category": "graffiti",
    "image_width": 1200,
    "image_height": 800,
    "generation_settings": {}
  }
}
```

The app uses only `vlm.description` as a suggestion. The report description
field remains editable; people can change or replace the suggestion, and
manual entry is always available. The category selects context for image
description only. In the current Swift submission path, the report contract
still emits `Graffiti Complaint`; the helper's `litter` option is for
description evaluation and does not enable litter submission.

## Errors and API key

`generate_description` raises `DescriptionGenerationError` if the image cannot
be opened, the category or API key is invalid/missing, or Gemini cannot return
a usable description. The CLI prints the failure to stderr, returns status 1,
and does not write a result JSON for a generation failure. The macOS app shows
the error and leaves manual description entry available. On iPhone, AI
description is unavailable and the app directs people to type a description.

The local helper reads `GEMINI_API_KEY` from its environment or the ignored
`vision/.env` file and sends the photo to Google's Gemini API. Do not put a key
in the app or expose it to an iPhone client. If the team later agrees to live
iPhone captions, first agree on a reachable backend and its interface; any
Gemini key must remain server-side. This documentation does not add that
backend or change the model.

## Offline tests

Install the documented Python dependency and run the unit tests from `vision/`:

```sh
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
.venv/bin/python -m unittest gemini_feature.test_feature
```

The unit tests mock Gemini calls. They do not require an API key, make paid
requests, or run the image-evaluation batch.
