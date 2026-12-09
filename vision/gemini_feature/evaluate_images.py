"""Evaluate every supported category image using Gemini."""
import argparse
import json
import platform
import re
import time
from datetime import datetime, timezone
from pathlib import Path

import PIL
from PIL import Image, ImageOps

from .backend import (
    MODEL_NAME,
    MODEL_REVISION,
    GeminiAPIError,
    generate_caption_with_model,
)
from .main import settings_for


PACKAGE_DIR = Path(__file__).resolve().parent
DEFAULT_IMAGES_DIR = PACKAGE_DIR.parent / "Testing" / "Images"
DEFAULT_OUTPUT_DIR = PACKAGE_DIR.parent / "Testing" / "Outputs"
# Spot-it reports only graffiti and litter.
CATEGORY_FOLDERS = {
    "graffiti": ("graffiti", "graffiti"),
    "litter": ("litter", "litter"),
}
IMAGE_EXTENSIONS = Image.registered_extensions()


def discover_cases(images_dir: Path) -> tuple[tuple[str, Path, str], ...]:
    """Find supported images and derive their category from the parent folder."""
    images_dir = images_dir.resolve()
    if not images_dir.is_dir():
        raise ValueError(f"Images directory does not exist: {images_dir}")

    cases = []
    for image_path in sorted(images_dir.rglob("*")):
        if not image_path.is_file() or image_path.suffix.lower() not in IMAGE_EXTENSIONS:
            continue
        relative_path = image_path.relative_to(images_dir)
        if len(relative_path.parts) < 2:
            raise ValueError(f"Image must be inside a category folder: {relative_path}")
        folder = relative_path.parts[0].lower()
        if folder not in CATEGORY_FOLDERS:
            raise ValueError(f"Unsupported image category folder: {folder}")

        prefix, category = CATEGORY_FOLDERS[folder]
        stem = image_path.name
        while Path(stem).suffix.lower() in IMAGE_EXTENSIONS:
            stem = Path(stem).stem
        slug = re.sub(r"[^a-z0-9]+", "_", stem.lower()).strip("_")
        case_id = f"{prefix}_{slug}"
        cases.append((case_id, relative_path, category))

    if not cases:
        raise ValueError(f"No supported images found in {images_dir}")
    case_ids = [case_id for case_id, _, _ in cases]
    if len(case_ids) != len(set(case_ids)):
        raise ValueError("Image filenames produce duplicate evaluation case IDs")
    return tuple(cases)


def evaluate_case(
    case_id: str, image_path: Path, category: str, images_dir: Path
) -> dict:
    started = time.perf_counter()
    with Image.open(image_path) as source:
        image = ImageOps.exif_transpose(source).convert("RGB")
        image.load()
    try:
        caption, model_name, token_usage, latency_ms = generate_caption_with_model(
            image, category
        )
        result = {"vlm": {"description": caption}}
    except GeminiAPIError as exc:
        result = {
            "failure": {"type": type(exc).__name__, "message": str(exc)},
            "vlm": None,
        }
        model_name, token_usage, latency_ms = MODEL_NAME, None, None

    result["diagnostics"] = {
        "model": model_name,
        "model_revision": MODEL_REVISION,
        "selected_category": category,
        "image_width": image.width,
        "image_height": image.height,
        "generation_settings": settings_for(model_name),
        "token_usage": token_usage,
        "latency_ms": latency_ms,
        "evaluation": {
            "case_id": case_id,
            "original_image": image_path.relative_to(images_dir).as_posix(),
            "selected_category": category,
            "python_version": platform.python_version(),
            "package_versions": {"Pillow": PIL.__version__},
            "processing_time_seconds": round(time.perf_counter() - started, 3),
            "model_initialization_included": False,
        },
    }
    return result


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Evaluate all supported category images using Gemini."
    )
    parser.add_argument(
        "--images-dir", type=Path, default=DEFAULT_IMAGES_DIR,
        help="root folder with category subfolders (default: Testing/Images)",
    )
    parser.add_argument(
        "--output-dir", type=Path, default=DEFAULT_OUTPUT_DIR,
        help="folder for timestamped results (default: Testing/Outputs)",
    )
    parser.add_argument(
        "--case", action="append",
        help="evaluate only this case ID; repeat to select multiple cases",
    )
    arguments = parser.parse_args(argv)
    images_dir = arguments.images_dir.resolve()
    try:
        cases = discover_cases(images_dir)
    except ValueError as exc:
        parser.error(str(exc))

    case_by_id = {case_id: relative_path for case_id, relative_path, _ in cases}
    selected_ids = arguments.case or list(case_by_id)
    unknown_ids = [case_id for case_id in selected_ids if case_id not in case_by_id]
    if unknown_ids:
        parser.error("unknown case IDs: " + ", ".join(unknown_ids))

    run_name = (
        "gemini_"
        + MODEL_NAME.replace(".", "-")
        + "_"
        + datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    )
    output_root = arguments.output_dir.resolve()
    output_root.mkdir(parents=True, exist_ok=True)
    output_directory = output_root / run_name
    output_directory.mkdir(exist_ok=False)
    failures = 0

    selected_cases = {case_id: (relative_path, category) for case_id, relative_path, category in cases}
    for case_id in selected_ids:
        relative_path, category = selected_cases[case_id]
        result = evaluate_case(
            case_id, images_dir / relative_path, category, images_dir
        )
        failures += "failure" in result
        output_path = output_directory / f"{case_id}.json"
        output_path.write_text(
            json.dumps(result, indent=2, ensure_ascii=False) + "\n",
            encoding="utf-8",
        )
        print(f"{case_id}: {output_path}")

    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())