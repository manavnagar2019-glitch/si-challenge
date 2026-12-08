import json
import platform
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import PIL
import torch
import transformers

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from main import (
    MODEL_NAME,
    MODEL_REVISION,
    DescriptionGenerationError,
    generate_description,
)


CASES = (
    ("clear_graffiti", "clear_graffiti.jpg"),
    ("stylized_graffiti", "stylized_graffiti.jpg"),
    ("blurry_graffiti", "blurry_graffiti.jpg"),
    ("close_up_graffiti", "close-up_graffiti.jpg"),
    ("no_graffiti", "no_graffiti.jpg"),
)


def main() -> int:
    run_name = (
        "blip_"
        + MODEL_REVISION[:8]
        + "_"
        + datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    )
    output_directory = ROOT / "Testing" / "Outputs" / run_name
    output_directory.mkdir(parents=True, exist_ok=False)

    package_versions = {
        "Pillow": PIL.__version__,
        "torch": torch.__version__,
        "transformers": transformers.__version__,
    }
    failures = 0

    for index, (case_id, image_name) in enumerate(CASES):
        image_path = ROOT / "Testing" / "Images" / image_name
        started = time.perf_counter()
        try:
            result = generate_description(image_path)
        except DescriptionGenerationError as exc:
            failures += 1
            result = {
                "failure": {
                    "type": "DescriptionGenerationError",
                    "message": str(exc),
                },
                "diagnostics": {
                    "model": MODEL_NAME,
                    "model_revision": MODEL_REVISION,
                },
            }
        elapsed = time.perf_counter() - started

        result["diagnostics"]["evaluation"] = {
            "case_id": case_id,
            "original_image": f"Testing/Images/{image_name}",
            "python_version": platform.python_version(),
            "package_versions": package_versions,
            "processing_time_seconds": round(elapsed, 3),
            "model_initialization_included": index == 0,
        }
        output_path = output_directory / f"{case_id}.json"
        output_path.write_text(
            json.dumps(result, indent=2, ensure_ascii=False) + "\n",
            encoding="utf-8",
        )
        print(f"{case_id}: {output_path.relative_to(ROOT)}")

    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
