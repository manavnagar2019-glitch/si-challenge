"""Image-description API and CLI backed only by Google Gemini."""
import argparse
import json
import sys
from os import PathLike
from pathlib import Path
from typing import Any

from PIL import Image, ImageOps

from .backend import (
    FALLBACK_GENERATION_SETTINGS,
    FALLBACK_MODEL_NAME,
    GENERATION_SETTINGS,
    MODEL_NAME,
    MODEL_REVISION,
    SUPPORTED_CATEGORIES,
    GeminiAPIError,
    generate_caption_with_model,
)


class DescriptionGenerationError(RuntimeError):
    """Raised when Gemini cannot generate an image description."""


def settings_for(model_name: str) -> dict[str, Any]:
    """Return the generation settings that were sent to this model."""
    if model_name == FALLBACK_MODEL_NAME:
        return FALLBACK_GENERATION_SETTINGS.copy()
    return GENERATION_SETTINGS.copy()


def generate_description(
    image_path: str | PathLike[str], *, selected_category: str = "graffiti"
) -> dict[str, Any]:
    """Return one editable Gemini description and image diagnostics."""
    try:
        with Image.open(image_path) as source:
            image = ImageOps.exif_transpose(source).convert("RGB")
            image.load()
    except (OSError, ValueError, TypeError, Image.DecompressionBombError) as exc:
        raise DescriptionGenerationError(
            f"Unable to open a supported image at {image_path!s}: {exc}"
        ) from exc

    try:
        caption, model_name, _, _ = generate_caption_with_model(
            image, selected_category
        )
    except GeminiAPIError as exc:
        raise DescriptionGenerationError(f"Gemini description failed: {exc}") from exc
    except Exception as exc:
        raise DescriptionGenerationError(
            f"Gemini description failed: {exc}"
        ) from exc

    if not isinstance(caption, str) or not caption.strip():
        raise DescriptionGenerationError("Gemini returned an empty description.")

    return {
        "vlm": {"description": caption.strip()},
        "diagnostics": {
            "model": model_name,
            "model_revision": MODEL_REVISION,
            "selected_category": selected_category,
            "image_width": image.width,
            "image_height": image.height,
            "generation_settings": settings_for(model_name),
        },
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Generate an editable image description with Gemini."
    )
    parser.add_argument("image_path", type=Path, help="image to describe")
    parser.add_argument(
        "--category",
        choices=SUPPORTED_CATEGORIES,
        default="graffiti",
        help="selected issue category (default: graffiti)",
    )
    parser.add_argument(
        "--model",
        choices=("gemini",),
        default="gemini",
        help="only gemini; kept because the Mac app passes --model gemini",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("result.json"),
        help="write the successful result as JSON (default: result.json)",
    )
    arguments = parser.parse_args(argv)

    try:
        result = generate_description(
            arguments.image_path, selected_category=arguments.category
        )
    except DescriptionGenerationError as exc:
        print(f"Description generation failed: {exc}", file=sys.stderr)
        return 1

    try:
        with arguments.output.open("w", encoding="utf-8") as output_file:
            json.dump(result, output_file, indent=2)
            output_file.write("\n")
    except (OSError, TypeError, ValueError) as exc:
        print(f"Unable to save result to {arguments.output}: {exc}", file=sys.stderr)
        return 1

    print(result["vlm"]["description"])
    print(f"Result saved to {arguments.output}")
    return 0