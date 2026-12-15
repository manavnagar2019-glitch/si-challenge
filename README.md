# Spot-it: `tim` branch (Gemini photo descriptions)

**Owner:** Tim · **Folder:** `vision/`

This branch is where Tim works on the Gemini helper that writes a short, editable description of a report photo. The Mac app runs it when you tap **Suggest a description with AI**. Right now this branch is the same as `main`.

## What's in `vision/`

- `main.py`: the command the app runs (`python main.py photo.jpg --category graffiti --output result.json`).
- `gemini_feature/backend.py`: sends the photo to Gemini, retrying once with a backup model if the main one is busy.
- `gemini_feature/main.py`: command-line options and the `result.json` it writes.
- `gemini_feature/test_feature.py`: offline tests, no key needed.
- `.env` (you create it, git ignores it): `GEMINI_API_KEY=...`

## Test it

```sh
cd vision
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
echo "GEMINI_API_KEY=paste-your-key-here" > .env     # free key: https://aistudio.google.com/apikey
.venv/bin/python -m unittest gemini_feature.test_feature                  # offline
.venv/bin/python main.py ~/Desktop/some-photo.jpg --category litter       # live, sends the photo to Google
```

`--category` is `graffiti` (default) or `litter`. Never commit the key.

## Next up

Redo the demo video with Manav (roadmap item 3).


## Merging into main

This README is only for this branch. When you merge into `main`, keep `main`'s README (the overall one) and drop this file's changes.

See [the main README](https://github.com/manavnagar2019-glitch/si-challenge/blob/main/README.md) for the whole app, one-time setup and the team roadmap.
