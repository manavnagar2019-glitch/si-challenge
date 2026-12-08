# SmolVLM2 maintenance-description handoff

This is a review handoff for Manav, not a live phone demo. The saved examples
are prerecorded local CPU results. The application prompt change below uses
the exact prompt from that saved run; **no fresh inference has been run against
the changed application code**. BLIP remains the default backend, and SmolVLM2
remains opt-in.

## Provenance and files

- Comparison runner: [`run_smolvlm2_maintenance_trial.py`](run_smolvlm2_maintenance_trial.py)
- Result manifest: [`Outputs/smolvlm2_maintenance_prompt_20261123T015400Z/manifest.json`](Outputs/smolvlm2_maintenance_prompt_20261123T015400Z/manifest.json)
- Saved per-image results and bit-for-bit input copies:
  [`Outputs/smolvlm2_maintenance_prompt_20261123T015400Z/`](Outputs/smolvlm2_maintenance_prompt_20261123T015400Z/)
- Original tracked demo inputs:
  [`Images/`](Images/)
- Baseline comparison:
  [`Outputs/smolvlm2_comparison.json`](Outputs/smolvlm2_comparison.json)
- Experiment code commit recorded in the manifest: `fc160458a27e0710374d3731859343c91d12a2f8`
- Runner SHA-256 recorded in the manifest:
  `ad396c495bb2e84dd493cab1d6e83addd7fa3c1d7945a79185154b19cf57850c`
- Model: `HuggingFaceTB/SmolVLM2-500M-Video-Instruct`
- Model and processor revision: `4cde9d208e19519c36917aa170fffc7e381aa0ad`
- Execution location: local Linux CPU, not a phone; CPU, float32, eager
  attention.
- Runtime versions recorded by the experiment environment: Python `3.14.2`,
  Pillow `13.0.0`, torch `2.15.0`, transformers `5.23.0`.

The manifest retains the exact per-image timings and all eight image hashes.
Those source copies match the corresponding tracked files in `Testing/Images/`.
They are deliberately retained, including the difficult blurry, close-up, and
small-range images; none were replaced to improve the outputs.
`graffiti_very_small_range.jpg` is PNG-encoded despite its `.jpg` extension;
the copy preserves the original bytes and filename.

| Input image | SHA-256 |
| --- | --- |
| `clear_graffiti.jpg` | `0b1de7b18e3040d8f2c0e259c72fcfcee6dde98ba76b9beeb06c8f6064bfdd6c` |
| `stylized_graffiti.jpg` | `1fb1bf6cfa26ca2bae89b2ba9a9ba55bd18bb43aa220019dd3c1bc8bf67bfee6` |
| `blurry_graffiti.jpg` | `15e8152f58a4ece640a5365ae7bbe57b4a05a86b9549159620e07ac42d195ec0` |
| `close-up_graffiti.jpg` | `c5f41aaa036e953796ec35cd60edc3e33e794f0f2cf32c5d0c776982433fd8c7` |
| `no_graffiti.jpg` | `72e6a1c4d0e4fd3a9fded666ef329ad11051ff53bfbe086d0f7d9ba62647c1b8` |
| `graffiti_wide_range.jpg` | `8466499b62a58c3b1f844c328a6279fcd8f7469235f1ce27ec1f2d972db11e34` |
| `graffiti_small_range.jpg` | `c24b49bdb3611a2b859a789a0e247680f37bfe5fbce14d0b93b53949c5a482b3` |
| `graffiti_very_small_range.jpg` | `4da1b5e183de32f23f2d39e26f815d1fd77a2e8c06beb3d9c346c332b8486127` |

The saved image review found no clearly legible face, license plate, or private
contact detail. The wide-view scene does include a distant pedestrian, vehicles,
and a police vehicle; this was a visual check, not a forensic privacy review.
Use these images only as the existing project demo/test assets.

## Exact prompt comparison

The application prompt at the time of the experiment was:

> Describe only what is visible in this photo in one short editable sentence. Mention the surface and visible markings or colors when clear. Do not invent text, measurements, locations, or objects. If the image is unclear, say so.

The exact prompt used for the saved experiment and now promoted in the
SmolVLM2 adapter is:

> Describe the visible markings and the surface they are on in one short sentence for a maintenance report. Do not transcribe or guess any letters, words, names, or numbers. Avoid details you cannot clearly see. If the image is too unclear to describe, say so.

No third prompt was introduced. The prompt-only application change preserves
the pinned revision, chat template, image placeholder and actual image input,
EXIF/RGB normalization, cached loading, eval/inference mode, completion-token
slicing, and generation settings (`max_new_tokens=64`, `do_sample=false`).
No beam search, sampling, quantization, arbitrary resize, or forced device or
attention change was added.

## Runner and timing interpretation

The runner calls `generate_description` for each of the eight cases inside one
Python process. The adapter's `lru_cache` therefore reuses its loaded model and
processor after the first image in that run. It does not persist across separate
CLI processes; each new Python process initializes its own model/processor.
This is a possible source of repeated startup/loading overhead when invoking
the CLI separately, not evidence that it caused the reported approximately
30-minute experience.

The manifest timestamps span `13m 20.206s`; the eight recorded
`processing_time_seconds` values sum to `798.169s`. The first case's `153.067s`
includes model initialization; the other cases mark initialization as
excluded. Each per-case timer wraps `generate_description`, not Python startup,
package imports, or result-file writing. Do not interpret these values as a
fresh phone measurement or as a guaranteed performance estimate.

## App interface and UI boundary

The Python application returns a successful result in this shape:

```python
{
    "vlm": {"description": "one editable description"},
    "diagnostics": {
        "model": "...",
        "model_revision": "...",
        "image_width": 0,
        "image_height": 0,
        "generation_settings": {},
    },
}
```

Ani's vision-fragment schema describes the inner description-only object. The
adapter is therefore:

```python
result = generate_description(image_path, backend=selected_backend)
vision_fragment = result["vlm"]  # {"description": "..."}
diagnostics = result["diagnostics"]  # keep separate from the fragment
```

Do not pass the outer result or diagnostics as fields of the vision fragment.
`DescriptionGenerationError` is a failure, not a successful empty or fabricated
description; route it through an explicit error/manual-entry path. The UI must
allow a person to edit or delete a suggested caption and enter a description
manually. When the selected photo changes, clear the prior generated
suggestion and its diagnostics so stale text is never shown as freshly
generated for the new photo. Model wording that signals uncertainty must remain
an uncertain, editable suggestion, not be converted into a positive
classification or reportable-success state.

The Python prototype does not implement that iPhone UI or Apple Vision
integration. Confirm the adapter boundary with Ani and Manav before wiring the
shared app flow.

## Validation and limitations

Use offline/mock tests and static checks only for this handoff. No inference,
weight download, phone port, or new test set is part of the change. The saved
captions are qualitative suggestions, not validated OCR, confidence scores,
graffiti classification, or authorization to file a report.

For future photos, aim for sharp, well-lit images with the affected surface
visible and markings large enough to see. Do not discard difficult comparison
images to make results look better.
