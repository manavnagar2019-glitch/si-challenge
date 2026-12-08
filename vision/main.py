import argparse
import json
import sys
from os import PathLike
from pathlib import Path
from typing import Any, Callable

from PIL import Image, ImageOps

from gemini_backend import CATEGORIES, GENERATION_SETTINGS, MODEL_NAME, MODEL_REVISION


class DescriptionGenerationError(RuntimeError):
    """Raised when an image description cannot be generated."""


def parse_model_answer(text: str) -> tuple[str, str]:
    """Split the model's JSON answer into (category, description).

    Anything that isn't one of the known categories becomes "uncertain", so the
    app always asks the person instead of guessing. Plain text (not JSON) is
    treated as an uncertain description.
    """
    try:
        answer = json.loads(text)
    except (json.JSONDecodeError, TypeError):
        return "uncertain", text.strip()
    if not isinstance(answer, dict):
        return "uncertain", text.strip()
    category = answer.get("category")
    category = category.strip().lower() if isinstance(category, str) else ""
    if category not in CATEGORIES:
        category = "uncertain"
    description = answer.get("description")
    description = description.strip() if isinstance(description, str) else ""
    return category, description


def generate_description(
    image_path: str | PathLike[str],
    *,
    caption_generator: Callable[[Image.Image], str] | None = None,
    backend: str = "gemini",
) -> dict[str, Any]:
    """Return one editable description and diagnostics for an image."""
    if backend != "gemini":
        raise DescriptionGenerationError(f"Unknown caption backend: {backend!r}")
    try:
        with Image.open(image_path) as source:
            image = ImageOps.exif_transpose(source).convert("RGB")
            image.load()
    except (OSError, ValueError, TypeError, Image.DecompressionBombError) as exc:
        raise DescriptionGenerationError(
            f"Unable to open a supported image at {image_path!s}: {exc}"
        ) from exc

    model_name = MODEL_NAME
    model_revision = MODEL_REVISION
    settings = GENERATION_SETTINGS.copy()
    try:
        if caption_generator is None:
            from gemini_backend import generate_caption_with_model

            caption, model_name = generate_caption_with_model(image)
        else:
            model_name, model_revision = "injected caption_generator", None
            settings = {}
            caption = caption_generator(image)
    except DescriptionGenerationError:
        raise
    except Exception as exc:
        raise DescriptionGenerationError(
            f"{backend} caption generation failed: {exc}"
        ) from exc

    if not isinstance(caption, str) or not caption.strip():
        raise DescriptionGenerationError(
            "The model returned an empty description."
        )
    category, description = parse_model_answer(caption)
    if not description:
        raise DescriptionGenerationError(
            "The model returned an empty description."
        )

    return {
        "classification": {"category": category},
        "vlm": {"description": description},
        "diagnostics": {
            "model": model_name,
            "model_revision": model_revision,
            "image_width": image.width,
            "image_height": image.height,
            "generation_settings": settings,
        },
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Classify one photo as graffiti or litter and describe it (Gemini)."
    )
    parser.add_argument("image_path", type=Path, help="image to describe")
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("result.json"),
        help="write the successful result as JSON (default: result.json)",
    )
    parser.add_argument(
        "--model",
        choices=("gemini",),
        default="gemini",
        help="caption backend (default: gemini)",
    )
    arguments = parser.parse_args(argv)

    try:
        result = generate_description(arguments.image_path, backend=arguments.model)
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

    print(f"Category: {result.get('classification', {}).get('category', 'uncertain')}")
    print(result["vlm"]["description"])
    print(f"Result saved to {arguments.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
