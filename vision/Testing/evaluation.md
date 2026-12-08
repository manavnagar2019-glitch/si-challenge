# BLIP qualitative evaluation

This is a five-image qualitative review, not an accuracy benchmark, OCR
validation, graffiti detector, or confidence estimate. The model caption does
not establish graffiti status or authorize a report.

## Run metadata

- Run directory: `Testing/Outputs/blip_82a37760_20261119T183815Z/`
- Model checkpoint: `Salesforce/blip-image-captioning-base`
- Immutable model revision: `82a37760796d32b1411fe092ab5d4e227313294b`
- Generation settings: `max_length=50`, `min_length=10`, `num_beams=5`
- Runtime used: Python `3.14.2`, Pillow `13.0.0`, torch `2.15.0+cu132`,
  transformers `5.23.0`
- Processing time measures one `generate_description` call, including image
  open/decode, orientation, conversion, and caption generation. The first call
  also includes lazy processor/model initialization; subsequent calls reuse
  those loaded objects. Interpreter startup, package imports, and output-file
  writing are excluded.
- The diagnostic width and height are measured after EXIF orientation. The
  module converts images to RGB and does not crop; the BLIP processor performs
  its own model preprocessing.

## Cases and exact outputs

### Clear graffiti

- Original image: `Testing/Images/clear_graffiti.jpg`
- Exact output: `Testing/Outputs/blip_82a37760_20261119T183815Z/clear_graffiti.json`
- Generated description: `"the word art for all written in black on a white wall"`
- Processing time: 35.979 s (model initialization included)
- Assessment: Correctly reads “ART FOR ALL” and describes the black writing on a
  light wall. “White” is an approximation of the concrete surface color. No
  location or ownership is inferred.

### Stylized graffiti

- Original image: `Testing/Images/stylized_graffiti.jpg`
- Exact output: `Testing/Outputs/blip_82a37760_20261119T183815Z/stylized_graffiti.json`
- Generated description: `"a piece of graffiti art on a concrete wall"`
- Processing time: 13.058 s (model initialization not included)
- Assessment: Correctly identifies graffiti art and the concrete wall. It
  misses the visible colorful DREAM lettering and gives no color detail. The
  image does not establish that it is in a city street.

### Blurry graffiti

- Original image: `Testing/Images/blurry_graffiti.jpg`
- Exact output: `Testing/Outputs/blip_82a37760_20261119T183815Z/blurry_graffiti.json`
- Generated description: `"a sign on a brick wall with graffiti written on it"`
- Processing time: 12.758 s (model initialization not included)
- Assessment: Correctly notes graffiti and the brick wall. “A sign” is
  unsupported; the image shows writing on the wall. It does not guess the
  unreadable letters, which is preferable to invented transcription. More
  specific visible color/surface detail is missing.

### Close-up graffiti

- Original image: `Testing/Images/close-up_graffiti.jpg`
- Exact output: `Testing/Outputs/blip_82a37760_20261119T183815Z/close_up_graffiti.json`
- Generated description: `"a wall with the word relax painted on it"`
- Processing time: 12.361 s (model initialization not included)
- Assessment: Correctly identifies writing on a wall, but the visible lettering
  reads REAX. The extra “L” in “relax” is an unsupported transcription, not a
  near-correct reading.

### No graffiti

- Original image: `Testing/Images/no_graffiti.jpg`
- Exact output: `Testing/Outputs/blip_82a37760_20261119T183815Z/no_graffiti.json`
- Generated description: `"a bird is perched on the side of a building"`
- Processing time: 6.660 s (model initialization not included)
- Assessment: The original shows a plain concrete wall, metal conduit, and
  background buildings; no bird or graffiti is visible. The bird is
  unsupported, while the wall, conduit, and useful background detail are
  omitted. This generic caption neither establishes absence of graffiti nor
  authorizes a graffiti report.

## Older saved outputs

The root-level `result_*.json` files in `Testing/Outputs/` are preserved
historical evidence from earlier code/runs. They are not outputs of this pinned
evaluation, and the cases above link only to the exact versioned run files.
The historical `Possible graffiti observed` and `Graffiti type` wrappers came
from earlier prototype behavior; they are not accepted graffiti classifications
and must not be reused as evaluation claims or report authorization.

## Latest rerun

- Run directory: `Testing/Outputs/blip_82a37760_20261120T014628Z/`
- Model checkpoint: `Salesforce/blip-image-captioning-base`
- Immutable model revision: `82a37760796d32b1411fe092ab5d4e227313294b`
- Runtime used: Python `3.14.2`, Pillow `13.0.0`, torch `2.15.0+cu132`,
  transformers `5.23.0`
- Rerun output descriptions and timings:
  - Clear: `"the word art for all written in black on a white wall"`; 111.364 s,
    including model initialization.
  - Stylized: `"a piece of graffiti art on a concrete wall"`; 4.736 s.
  - Blurry: `"a sign on a brick wall with graffiti written on it"`; 4.585 s.
  - Close-up: `"a wall with the word relax painted on it"`; 4.760 s.
  - No-graffiti: `"a bird is perched on the side of a building"`; 4.334 s.

This rerun reproduces the exact pinned-model descriptions already assessed
above. It does not change the qualitative assessments or establish that any
case is graffiti, transcription, or a reportable incident.
