"""Run a pinned SmolVLM2 maintenance-prompt trial and preserve its inputs."""
import hashlib
import json
import platform
import shutil
import subprocess
import sys
import time
from datetime import datetime, timezone
from importlib.metadata import version
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import smolvlm_backend
from main import generate_description


NEW_PROMPT = (
    "Describe the visible markings and the surface they are on in one short "
    "sentence for a maintenance report. Do not transcribe or guess any letters, "
    "words, names, or numbers. Avoid details you cannot clearly see. If the "
    "image is too unclear to describe, say so."
)
CASES = (
    ("clear_graffiti", "clear_graffiti.jpg"),
    ("stylized_graffiti", "stylized_graffiti.jpg"),
    ("blurry_graffiti", "blurry_graffiti.jpg"),
    ("close_up_graffiti", "close-up_graffiti.jpg"),
    ("no_graffiti", "no_graffiti.jpg"),
    ("graffiti_wide_range", "graffiti_wide_range.jpg"),
    ("graffiti_small_range", "graffiti_small_range.jpg"),
    ("graffiti_very_small_range", "graffiti_very_small_range.jpg"),
)
BASELINE = ROOT / "Testing" / "Outputs" / "smolvlm2_comparison.json"


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main() -> int:
    run_name = "smolvlm2_maintenance_prompt_" + datetime.now(timezone.utc).strftime(
        "%Y%m%dT%H%M%SZ"
    )
    output_directory = ROOT / "Testing" / "Outputs" / run_name
    image_directory = output_directory / "images"
    image_directory.mkdir(parents=True, exist_ok=False)

    baseline = json.loads(BASELINE.read_text(encoding="utf-8"))
    old_prompt = smolvlm_backend.PROMPT
    smolvlm_backend.PROMPT = NEW_PROMPT
    source_commit = subprocess.run(
        ["git", "rev-parse", "HEAD"],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
    ).stdout.strip()
    runner_hash = sha256(Path(__file__).resolve())

    manifest = {
        "experiment": "SmolVLM2 maintenance-description prompt comparison",
        "started_at_utc": datetime.now(timezone.utc).isoformat(),
        "code_commit": source_commit,
        "source_commit": source_commit,
        "experiment_runner": "Testing/run_smolvlm2_maintenance_trial.py",
        "experiment_runner_sha256": runner_hash,
        "code_commit_scope": "Committed application/model code; runner is uncommitted.",
        "model": smolvlm_backend.MODEL_NAME,
        "model_revision": smolvlm_backend.MODEL_REVISION,
        "old_prompt": old_prompt,
        "new_prompt": NEW_PROMPT,
        "generation_settings": smolvlm_backend.GENERATION_SETTINGS,
        "model_load_settings": {
            "device": "cpu",
            "dtype": "float32",
            "attention_implementation": "eager",
        },
        "inference_location": "Local CPU; no injected caption generator; not a phone test.",
        "runtime": {
            "python": platform.python_version(),
            "platform": platform.platform(),
            "packages": {
                name: version(name)
                for name in ("Pillow", "torch", "transformers")
            },
        },
        "baseline_comparison": "Testing/Outputs/smolvlm2_comparison.json",
        "original_images_directory": f"Testing/Outputs/{run_name}/images/",
        "cases": [],
    }

    for index, (case_id, image_name) in enumerate(CASES):
        source_image = ROOT / "Testing" / "Images" / image_name
        copied_image = image_directory / image_name
        shutil.copy2(source_image, copied_image)
        image_hash = sha256(source_image)
        started = time.perf_counter()
        result = generate_description(source_image, backend="smolvlm2")
        elapsed = round(time.perf_counter() - started, 3)

        baseline_case = next(
            item for item in baseline["cases"] if item["image"].endswith(image_name)
        )
        item = {
            "case_id": case_id,
            "original_image": f"images/{image_name}",
            "image_sha256": image_hash,
            "baseline_smolvlm2_caption": baseline_case["smolvlm2_caption"],
            "result": result,
            "processing_time_seconds": elapsed,
            "model_initialization_included": index == 0,
        }
        output_path = output_directory / f"{case_id}.json"
        output_path.write_text(
            json.dumps(item, indent=2, ensure_ascii=False) + "\n",
            encoding="utf-8",
        )
        manifest["cases"].append(
            {
                "case_id": case_id,
                "original_image": item["original_image"],
                "image_sha256": image_hash,
                "baseline_smolvlm2_caption": baseline_case["smolvlm2_caption"],
                "new_caption": result["vlm"]["description"],
                "output": f"{case_id}.json",
                "processing_time_seconds": elapsed,
                "model_initialization_included": index == 0,
            }
        )
        print(f"{case_id}: {result['vlm']['description']}")

    manifest["completed_at_utc"] = datetime.now(timezone.utc).isoformat()
    (output_directory / "manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    print(f"Results and original images saved to {output_directory.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
